require "test_helper"

# Every order of what he can do with a send (approve, withdraw, approve again, take the first run up, undo the export, redo it),
# with each of the two runs stopped at each point, and every run taken up once more at the end. Whatever comes, no second Doc is
# made without the yes that says a send went unconfirmed, nothing leaves but under the one yes that shows it, and the page's
# sentence is true after every step.
class Export::DriveOrdersTest < ActiveSupport::TestCase
  include DiskFixtures, FakeDocs, UndoVoice

  ACTS = %i[ approve withdraw approve_again retry undo redo ].freeze
  # The ones that make sense: nothing before his first yes but the undo and its redo, and no redo before its undo.
  ORDERS = ACTS.permutation.select { |order| %i[ withdraw approve_again retry ].all? { order.index(it) > order.index(:approve) } && order.index(:redo) > order.index(:undo) }.freeze
  # Where a run stops: not at all; never begun; refused before the agent; the agent dead before or after it wrote; its answer
  # kept and Brain dead before the step was.
  STOPS = %i[ none unbegun refused before after kept ].freeze

  setup { open_the_drive }

  # Without the undo and the redo, every order with every pair of stops; with them, an even share of the orders with each stop of
  # the first run, whose endings and second stops vary from one group of six to the next. All 6,480 walks take the better part of an hour: EVERY_ORDER=1 walks them.
  SENDS = ORDERS.map { it - %i[ undo redo ] }.uniq.freeze

  test "has every order there is" do
    assert_equal [ 90, 6 ], [ ORDERS.size, SENDS.size ]
  end

  STOPS.each.with_index do |first, at|
    test "holds in every order of sends, with the first run stopped at #{first} and the second at each point" do
      STOPS.each { |second| SENDS.each { walk(it, first, second, earlier: false) } }
    end

    test "holds in the orders with an undo and a redo, with the first run stopped at #{first} and the second in turn, over an earlier version" do
      ORDERS.each_slice(STOPS.size).with_index do |orders, group|
        walk(orders[(at + group) % STOPS.size], first, STOPS[(group + group / STOPS.size) % STOPS.size], earlier: true)
      end
    end

    if ENV["EVERY_ORDER"]
      STOPS.product([ true, false ]).each do |second, earlier|
        test "holds in every order, with the runs stopped at #{first} and #{second}, #{earlier ? "over an earlier version" : "from the first"}" do
          ORDERS.each { walk(it, first, second, earlier:) }
        end
      end
    end
  end

  private
    def walk(order, first, second, earlier:)
      begin_with(@turn = @turn.to_i + 1, earlier:)
      [ *order, :take_all_up ].each.with_index do |act, done|
        step(act, first, second)
        hold([ first, second, earlier, *order.first(done + 1) ].inspect)
      end
    end

    # A goal of its own, so each order has a Doc of its own.
    def begin_with(turn, earlier:)
      @goal = goals(:sem_sustos).dup.tap { it.update!(code: "GOAL-#{1000 + turn}", title: "Um") }.code
      docs.clear
      @yeses, @handed, @given = {}, [], []
      @exports, @first = [], nil
      write("Um") && say_yes && carry_out(@given.last, :none) if earlier
      write("Dois")
    end

    def write(title)
      Goal.find_by!(code: @goal).update_columns(title:)
      acting_as(:owner) { Export.write(kind: "goal", subject: @goal, drive: FakeDocs::LINK) }.tap { @exports << it }
    end

    def step(act, first, second)
      case act
      when :approve then say_yes && carry_out(@first = @given.last, first)
      when :approve_again then say_yes && carry_out(@given.last, second)
      when :withdraw then @yeses.values.last&.then { |yes| acting_as(:owner) { yes[:approval].reload.withdraw } }
      when :retry then take_up(@first)
      when :take_all_up then @given.each { take_up(it) }
      when :undo then undo(exported(@exports.last))
      when :redo then @exports.last.events.find_by(action: "export_undone")&.then { undo(it) }
      end
    rescue Brain::Error
      nil # refused, which is an answer too
    end

    def take_up(run)
      return unless run

      acting_as(:owner) { run.reload.interrupted? ? run.resume : run.retry }
      carry_out(run, :none) if run.reload.queued?
    rescue Brain::Error
      nil
    end

    # His yes to the one that waits on the page, as it is shown to him.
    def say_yes
      return unless (waiting = Export::Drive.waiting.find { it.subject_code == @goal })

      shown = fresh(waiting).then { { payload: it.payload, destination: it.destination } }
      @given << approve(waiting)
      approval = waiting.reload.approval
      @yeses[approval.id] = shown.merge(approval:, handed: @handed.size)
    end

    def carry_out(run, stop)
      case stop
      when :unbegun then return
      when :refused then just_before(Doors::AgentRun, :call) { raise Brain::Error::Validation.new("sem agente", field: "door") }
      when :before, :after then self.dies = stop
      when :kept then just_after(Doors::AgentRun, :call) { raise Interrupt }
      end
      run.reload.execute_now
    rescue Interrupt
      nil
    ensure
      self.dies = nil
      DiskFixtures::Seam::HOOKS.clear
    end

    # What reached the agent, checked as it does.
    def writing(asked)
      row = EgressEntry.door_runs.last
      yes = @yeses[row.approval_id]
      assert yes, "a send under no yes of his"
      assert_equal yes[:payload], asked
      assert_not_predicate yes[:approval].reload, :withdrawn?
      assert_not_includes @handed.pluck(:approval), row.approval_id, "one yes, one send"
      assert @handed.drop(yes[:handed]).all? { it[:row].reload.attempt }, "a send nothing confirmed since his yes"
      @handed << { approval: row.approval_id, row: }
      super
    end

    def hold(order)
      # Only a yes to a new Doc, after a send that nothing confirms, may make another.
      told = @yeses.values.count { it[:destination].start_with?("um documento novo") && it[:destination].include?("ninguém confirmou") }
      assert_operator docs.size, :<=, 1 + told, order

      @exports.each do |export|
        drive = fresh(export)
        holds = docs.values.last&.then { it[:text].chomp.chomp == text_of(export).chomp }
        sentence = drive.standing
        true_now = case sentence
        when "there" then holds && drive.stands?
        when "still_there" then holds && !drive.stands?
        when "waiting" then drive.stands? && drive.trouble.nil? && Export::Drive.waiting.include?(export)
        when "held" then drive.stands? && drive.trouble.present?
        when "at_work" then Run.where(status: Run::STATUSES[:queued]).any? { it.arguments["export"] == export.id }
        when "unsure" then EgressEntry.door_runs.last.attempt.nil?
        when "not_standing" then !drive.stands?
        end
        assert true_now, "#{order}: #{export.code} says #{sentence}"
      end
    end
end
