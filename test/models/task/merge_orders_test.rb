require "test_helper"

# Merge, drop, reopen, close, a change of status, of the title, a note, a block and Desfazer, in orders nobody would think to write, by a
# fixed seed. What each task should be is kept here by the operation that was made, never read from the events: an undo gives back what
# was before. What is offered is done, never refused, never over a change that still holds, and wherever a walk stops, undoing the newest
# change that stands, again and again, ends where it began.
class Task::MergeOrdersTest < ActiveSupport::TestCase
  WALKS, STEPS = 36, 18
  # A task's status, what it duplicates, the merge that ended it, and the status it had when it ended.
  State = Data.define(:status, :into, :merge, :had) do
    def self.open(status) = new(status:, into: nil, merge: nil, had: nil)
  end

  test "gives back what was there, and ties each drop to its own merge, in any order" do
    @undone = Hash.new(0)
    WALKS.times { |seed| ActiveRecord::Base.transaction(requires_new: true) { walk(seed); raise ActiveRecord::Rollback } }

    %w[ task_merged task_unmerged task_dropped task_reopened task_closed task_updated task_noted task_blocked ].each { assert_operator @undone[it], :>, 3, "#{it}: too few undone to say anything" }
  end

  test "takes every walk back to where it began, the newest change first, with nothing of any task lost" do
    changes, @undone = 0, Hash.new(0)
    WALKS.times do |seed|
      ActiveRecord::Base.transaction(requires_new: true) do
        walk(seed)
        changes += unwind
        assert_equal @origin, whole_state, @log.join("\n")
        raise ActiveRecord::Rollback
      end
    end

    assert_operator changes, :>, WALKS * 3
  end

  private
    # Desfazer on the newest change it is offered for, until there is none.
    def unwind
      steps = 0

      while (newest = offered.select { change?(it) }.last)
        @log << "unwind #{newest.id} #{newest.action} #{newest.code}"
        acting_as(:owner) { newest.undo }
        steps += 1
        assert_operator steps, :<, STEPS * 10, "it never ends\n#{@log.first(STEPS + 1).join("\n")}"
      end

      steps
    end

    def offered
      states = Event.undo_states(events)
      events.select { states[it.id] == :undoable }
    end

    # A change, or the redo of one: what an undo took back is no change to undo.
    def change?(event) = event.undoes_event.nil? || !change?(event.undoes_event)

    # All a merge may touch: the fields, the people, the blocks and the notes people wrote. Of the status, that the task is open: one he
    # reopened himself is "aberta", and stays so.
    def whole_state
      @tasks.map do |task|
        [ task.reload.attributes.except("updated_at", "status"), task.open?, task.people.reload.map(&:slug).sort, task.blocked_by.reload.map(&:code).sort, task.unblocks.reload.map(&:code).sort,
          task.notes.reload.reject { it.author == "system" }.map(&:body) ]
      end
    end

    def walk(seed)
      @random, @log, @before = Random.new(seed), [ "seed #{seed}" ], {}
      @tasks = tasks(:cardapio, :forno, :das).each(&:reload)
      acting_as(:owner) { @tasks.each { |task| task.edit(status: other_status(task)) } }
      @blockers = tasks(:centeio, :farinha)
      acting_as(:owner) { tasks(:forno_novo).add_blocker(@tasks.first) } # what a merge carries over, and has to give back
      @tasks.second.update!(link: "https://exemplo.test/das")
      @floor = Event.maximum(:id)
      @origin = whole_state
      @states = @tasks.to_h { [ it.id, State.open(it.reload.status) ] }

      STEPS.times do
        last, was = Event.maximum(:id), @states.dup
        undoable = offered
        undoable.any? && @random.rand < 0.6 ? undo(pick(undoable)) : act
        events.each { @before[it.id] = was if it.id > last }
        check
      end
    end

    # The newest one half of the time: an undo, its own undo, and that again are where the chains get long.
    def pick(undoable) = @random.rand < 0.5 ? undoable.last : undoable.sample(random: @random)

    def act
      task, other = @tasks.sample(2, random: @random).each(&:reload)
      act = (task.open? ? %i[ merge merge drop drop_as_duplicate close status title note block ] : %i[ reopen ]).sample(random: @random)
      return if act == :merge && !other.open?
      return if act == :block && (free = @blockers - task.blocked_by.to_a).none?

      @log << "#{act} #{task.code} #{other.code}"
      ended = State.new(status: "descartada", into: nil, merge: nil, had: task.status)
      @states[task.id] = acting_as(:owner) do
        case act
        when :merge then task.merge(into: other, title: ("Título de #{@log.size}" if @random.rand < 0.3)).then { ended.with(into: other.code, merge: last_merge) }
        when :drop then task.drop(reason: "não vai ser feita").then { ended }
        when :drop_as_duplicate then task.drop(reason: "é a mesma", duplicate_of: other).then { ended.with(into: other.code) }
        when :close then task.close(how: "feita").then { ended.with(status: "fechada") }
        when :reopen then task.reopen(reason: "ainda falta").then { State.open("aberta") }
        when :status then other_status(task).then { |status| task.edit(status:); State.open(status) }
        when :title then task.edit(title: "Nome de #{@log.size}").then { @states[task.id] }
        when :note then task.add_note("Nota de #{@log.size}").then { @states[task.id] }
        when :block then task.add_blocker(free.sample(random: @random)).then { @states[task.id] }
        end
      end
    end

    def undo(event)
      @log << "undo #{event.id} #{event.action} #{event.code}"
      code = event.particulars["from"] || event.code
      id = @tasks.find { it.code == code }.id
      acting_as(:owner) { event.undo }
      assert_equal event.code, @states[id].into, "undid another merge\n#{@log.join("\n")}" if event.action == "task_merged"

      @undone[event.action.to_s] += 1
      @states[id] =
        case event.action.to_s
        when "task_merged" then State.open(@states[id].had)
        when "task_unmerged" then State.new(status: "descartada", into: event.code, merge: last_merge, had: @states[id].status)
        else @before[event.id][id]
        end
    rescue Brain::Error::Validation => error
      flunk "offered, and refused: #{error.message}\n#{@log.join("\n")}"
    end

    def check
      over = offered.select { |event| !event.action.in?(Task::MergeParts::PAIR) && @states[event.eventable_id].merge&.>(event.id) }
      assert_empty over.map { "#{it.id} #{it.action} #{it.code}" }, "offered under a merge that holds\n#{@log.join("\n")}"

      @tasks.each do |task|
        state = @states[task.id]
        assert_equal [ state.status, state.into ], [ task.reload.status, task.duplicate_of&.code ], @log.join("\n")
        next unless task.dropped?

        drop = events.select { it.action == "task_dropped" && it.eventable_id == task.id }.last
        whole = Event.undone_through([ drop ])[drop.id]
        assert_equal [ state.merge ], [ whole&.id ], "#{drop.id}\n#{@log.join("\n")}"
      end
    end

    def events = Event.where(eventable_type: "Task", eventable_id: @tasks.map(&:id), id: @floor.succ..).order(:id).to_a
    def last_merge = Event.where(action: "task_merged").maximum(:id)
    def other_status(task) = (Task::OPEN_STATUSES - [ task.status ]).sample(random: @random)
end
