require "test_helper"

# Merge, drop, reopen, close, a change of status and Desfazer, in orders nobody would think to write, by a fixed seed. What each
# task should be is kept here by the operation that was made, never read from the events: an undo gives back what was before.
class Task::MergeOrdersTest < ActiveSupport::TestCase
  WALKS, STEPS = 24, 14
  # A task's status, what it duplicates, the merge that ended it, and the status it had when it ended.
  State = Data.define(:status, :into, :merge, :had) do
    def self.open(status) = new(status:, into: nil, merge: nil, had: nil)
  end

  test "gives back what was there, and ties each drop to its own merge, in any order" do
    @undone = Hash.new(0)
    WALKS.times { |seed| ActiveRecord::Base.transaction(requires_new: true) { walk(seed); raise ActiveRecord::Rollback } }

    %w[ task_merged task_unmerged task_dropped task_reopened task_closed ].each { assert_operator @undone[it], :>, 3, "#{it}: too few undone to say anything" }
  end

  private
    def walk(seed)
      @random, @log, @before = Random.new(seed), [ "seed #{seed}" ], {}
      @tasks = tasks(:cardapio, :forno, :das).each(&:reload)
      acting_as(:owner) { @tasks.each { |task| task.edit(status: other_status(task)) } }
      @floor = Event.maximum(:id)
      @states = @tasks.to_h { [ it.id, State.open(it.reload.status) ] }

      STEPS.times do
        last, was = Event.maximum(:id), @states.dup
        states = Event.undo_states(events)
        undoable = events.select { states[it.id] == :undoable }
        undoable.any? && @random.rand < 0.5 ? undo(undoable.sample(random: @random)) : act
        events.each { @before[it.id] = was if it.id > last }
        check
      end
    end

    def act
      task, other = @tasks.sample(2, random: @random).each(&:reload)
      act = (task.open? ? %i[ merge merge drop drop_as_duplicate close status ] : %i[ reopen ]).sample(random: @random)
      return if act == :merge && !other.open?

      @log << "#{act} #{task.code} #{other.code}"
      ended = State.new(status: "descartada", into: nil, merge: nil, had: task.status)
      @states[task.id] = acting_as(:owner) do
        case act
        when :merge then task.merge(into: other).then { ended.with(into: other.code, merge: last_merge) }
        when :drop then task.drop(reason: "não vai ser feita").then { ended }
        when :drop_as_duplicate then task.drop(reason: "é a mesma", duplicate_of: other).then { ended.with(into: other.code) }
        when :close then task.close(how: "feita").then { ended.with(status: "fechada") }
        when :reopen then task.reopen(reason: "ainda falta").then { State.open("aberta") }
        when :status then other_status(task).then { |status| task.edit(status:); State.open(status) }
        end
      end
    end

    # An undo refused changes nothing, and #check holds it to that.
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
      @log << "refused: #{error.message}"
    end

    def check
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
