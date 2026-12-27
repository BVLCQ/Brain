require "test_helper"

# Two processes that come at once for the same block of a closed task (P6-02f), in a Brain of their own: whoever comes second finds the calendar
# taken, or nothing left, and the agent is asked to delete once.
class FocusRemoveClosedRaceTest < ActiveSupport::TestCase
  include ChildBrain

  AT_ONCE = <<~'RUBY'
    require "active_job/test_helper"
    require Rails.root.join("test/support/fake_harness_machine").to_s
    require Rails.root.join("test/support/fake_calendar").to_s
    Health::Checks.machine = Struct.new(:data_dir).new(Pathname(ENV.fetch("CHILD_FILES")).join("dados").tap(&:mkpath))
    # `runner` caches a query until this process writes, and here others do.
    ActiveRecord::Base.connection_pool.disable_query_cache!

    class World
      include FakeCalendar
      def initialize = Harness.machine = @harness_machine = FakeHarnessMachine.new
      def machine = @harness_machine
      def connect_agent(*) = Harness.find_by!(slug: "claude-code").update_columns(mcp_registered: true, cli_installed: true, skill_installed: true, hook_installed: true)
      def acting_as(who, &) = Current.set(presence: who.to_s, via: "ui", &)
    end

    # SQLite's connections do not cross a fork, so the parent has none open when it does.
    def apart(&)
      ActiveRecord::Base.connection_handler.clear_all_connections!(:all)
      fork(&)
    end

    world = World.new
    world.open_the_calendar
    day = Current.zone.now.to_date + 1
    Shift.delete_all
    Shift.create!(weekday: day.cwday, start_time: "08:00", end_time: "12:00")
    plan = world.acting_as(:owner) { Focus::Plan.make }
    world.acting_as(:owner) do
      payload = Focus::Delivery.putting(plan).payload
      plan.track_event(:sent, particulars: { payload: })
      Doors::Calendar::Sending.start(world.calendar_door, payload:).execute_now
    end
    Task.where(code: plan.blocks.map(&:task)).update_all(status: "fechada")
    world.turns.clear

    log = Pathname(ENV.fetch("CHILD_FILES")).join("said").tap { it.dirname.mkpath }
    at = Time.now + 1
    2.times.map do
      apart do
        calendar = world.machine.answer
        world.machine.answer = ->(call) { sleep 0.3; calendar.call(call) }
        sleep [ at - Time.now, 0 ].max
        said = begin
          world.round
        rescue => error
          "#{error.class}: #{error.message}"
        end
        File.open(log, "a") { it.write("#{JSON.generate([ said, world.turns.count { |turn| turn[:allowed].include?("delete_event") } ])}\n") }
        Process.exit!(0)
      end
    end.each { Process.wait(it) }
    world.machine.remove
    puts "RESULT#{JSON.generate({ blocks: plan.blocks.size, said: log.readlines.map { JSON.parse(it) }, removed: Event.where(action: "focus_removed").count, left: Focus::Standing.new.closed.size })}"
  RUBY

  test "one of the two asks for it and records it, once" do
    result = child_result(AT_ONCE)
    first, second = result["said"].partition { |_, deletes| deletes.positive? }

    assert_equal [ 1, 1 ], [ first.size, second.size ], result.inspect
    assert_equal 1, first.sole.last
    assert_match(/de tarefas? fechadas? tirados? da agenda\.\z/, first.sole.first)
    assert_match(/\ARun::Skipped: /, second.sole.first)
    assert_equal [ result["blocks"], 0 ], result.values_at("removed", "left")
  end
end
