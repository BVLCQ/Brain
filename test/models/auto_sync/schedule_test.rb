require "test_helper"

# When the routine runs (P4-11a; spec/07 §5, G-05): at each time the owner set, once a day, in the machine's zone; with no
# time, before the day's first shift. A time is covered once a round of the day ran for it or for a later one; a time the
# machine slept through is missed, and with catch-up on it runs once, the latest missed one. The schedule's look (tick)
# starts the round as the system, and nothing runs while off or while a round is under way. The zones testing.md names.
class AutoSync::ScheduleTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  ZONES = %w[ UTC America/Sao_Paulo Pacific/Kiritimati ].freeze
  # A Monday in the fixtures' week, and the time before its first shift (04:00, shifts.yml).
  MONDAY = Date.new(2026, 12, 21)

  test "runs before the day's first shift when the owner set no time, once, within a grace, in every zone" do
    ZONES.each do |zone|
      with_zone(zone) do
        schedule = schedule(times: [], catch_up: false)

        assert_nil schedule.due(at(MONDAY, "03:39")), zone
        assert_equal [ "03:40", false ], schedule.due(at(MONDAY, "03:40")), zone
        assert_equal [ "03:40", false ], schedule.due(at(MONDAY, "03:49")), zone
        assert_nil schedule.due(at(MONDAY, "03:51")), "#{zone}: a time the machine slept through is missed"
        assert_nil schedule.due(at(MONDAY + 1, "09:00")), "#{zone}: no shift that day, no default time"
        assert_nil schedule.due(at(MONDAY - 1, "09:00")), "#{zone}: Sunday has no shift"
        assert_equal({ MONDAY => %w[ 03:40 ], MONDAY + 1 => [] }, { MONDAY => schedule.marks_on(MONDAY), MONDAY + 1 => schedule.marks_on(MONDAY + 1) })
        assert_equal "03:40", schedule.before_first_shift(MONDAY)
        assert_equal "03:40", schedule.before_earliest_shift
      end
    end
  end

  test "runs at each time set, once a day, the later ones after the earlier, with a round of the day covering its time" do
    with_zone("UTC") do
      schedule = schedule(times: %w[ 07:40 13:00 ], catch_up: false)

      assert_equal [ "07:40", false ], schedule.due(at(MONDAY, "07:40"))
      assert_equal %w[ 07:40 13:00 ], schedule.times_on(MONDAY), "the owner's times come before the default on every day"
      assert_equal %w[ 07:40 13:00 ], schedule.marks_on(MONDAY + 2)

      round(MONDAY, "07:40")
      assert_nil schedule.due(at(MONDAY, "07:45")), "the time ran: once a day"
      assert_equal [ "13:00", false ], schedule.due(at(MONDAY, "13:02"))
      assert_nil schedule.due(at(MONDAY, "13:11")), "missed with catch-up off"
      assert_nil schedule.due(at(MONDAY + 1, "07:30")), "tomorrow's time is not due yet"
      assert_equal [ "07:40", false ], schedule.due(at(MONDAY + 1, "07:40")), "a new day runs its times again"
    end
  end

  test "catches up once after a sleep, the latest missed time, and that round covers the earlier ones" do
    with_zone("UTC") do
      schedule = schedule(times: %w[ 07:40 13:00 ])

      assert_equal [ "13:00", true ], schedule.due(at(MONDAY, "15:00")), "two times missed: the latest one, once"
      assert_nil schedule.due(at(MONDAY + 1, "01:00")), "yesterday's missed times are not caught up tomorrow"

      round(MONDAY, "13:00", catch_up: true)
      assert_nil schedule.due(at(MONDAY, "15:05")), "the catch-up ran: no second one"
      assert_nil schedule.due(at(MONDAY, "07:45")), "and it covers the earlier time"

      round(MONDAY + 1, "07:40")
      assert_equal [ "13:00", true ], schedule.due(at(MONDAY + 1, "15:10")), "an earlier round of the day leaves the later missed time due"

      assert_nil schedule(catch_up: false).due(at(MONDAY + 1, "15:00")), "with catch-up off nothing runs for a missed time"
    end
  end

  test "runs nothing while Auto-sync is off, and with no time and no shift in the week" do
    with_zone("UTC") do
      off = schedule(enabled: false)

      assert_nil off.due(at(MONDAY, "03:45"))
      assert_empty off.marks_on(MONDAY)
      assert_nil off.next_round(at(MONDAY, "03:30"))

      none = AutoSync::Schedule.new(settings(times: []), [])
      assert_nil none.due(at(MONDAY, "03:45"))
      assert_nil none.next_round(at(MONDAY, "03:30"))
      assert_nil none.before_earliest_shift
    end
  end

  test "says when the next round starts, the default marked, a catch-up as now, and nothing when none will" do
    with_zone("UTC") do
      schedule = schedule(times: [], catch_up: true)

      assert_equal [ MONDAY, "03:40", true, false ], schedule.next_round(at(MONDAY - 1, "10:00")).then { [ it.at.to_date, it.time, it.default, it.catch_up ] }
      assert_equal [ MONDAY + 1, "07:40", false, false ], schedule(times: %w[ 07:40 ], catch_up: false).next_round(at(MONDAY, "09:00")).then { [ it.at.to_date, it.time, it.default, it.catch_up ] },
        "tomorrow, since today's time passed with catch-up off"
      assert_equal [ true, "03:40", true ], schedule.next_round(at(MONDAY, "04:00")).then { [ it.catch_up, it.time, it.default ] }, "a missed time with catch-up on is next, now"
      assert_equal [ MONDAY + 7, "03:40", true, false ], schedule(times: [], catch_up: false).next_round(at(MONDAY, "04:00")).then { [ it.at.to_date, it.time, it.default, it.catch_up ] },
        "today's time passed with catch-up off and no other day has a shift: next week's"
      assert_nil schedule(enabled: false).next_round(at(MONDAY, "03:00"))
    end
  end

  test "starts the round due now as the system, recording the day, the time and whether it is a catch-up; never a second while one runs" do
    with_zone("UTC") do
      schedule(times: [], catch_up: true)
      travel_to at(MONDAY, "03:40")
      importing = acting_as(:owner) { Run.create!(kind: Brain2::Import::KIND, arguments: {}, presence: "owner", actor_kind: "user") }
      assert_nil acting_as(:system) { AutoSync::Schedule.tick(settings: settings(times: []), shifts: Shift.ordered.to_a) }, "it waits for the import"
      importing.update!(status: Run::STATUSES[:canceled])
      run = acting_as(:system) { AutoSync::Schedule.tick(settings: settings(times: []), shifts: Shift.ordered.to_a) }

      assert run
      assert_equal %w[ services repositories agent focus folders memory exports backup brief update ], run.steps.map(&:key)
      assert_equal({ "date" => "2026-12-21", "slot" => "03:40", "catch_up" => false }, run.arguments)
      assert_equal [ "system", "sistema" ], [ run.presence, run.events.sole.prov ]
      assert_enqueued_with job: Run::ExecutionJob, args: [ run ]

      assert_nil acting_as(:system) { AutoSync::Schedule.tick(settings: settings(times: []), shifts: Shift.ordered.to_a) }, "one round at a time"
      assert_equal 1, Run.where(kind: AutoSync::KIND).count

      run.update!(status: Run::STATUSES[:canceled])
      travel_to at(MONDAY, "09:00")

      assert_nil acting_as(:system) { AutoSync::Schedule.tick(settings: settings(times: []), shifts: Shift.ordered.to_a) }, "a canceled round still covers its time: the owner canceled it"
      assert_equal 1, Run.where(kind: AutoSync::KIND).count
      travel_back
    end
  end

  test "reads the schedule from config/recurring.yml and runs from it as the system" do
    entry = YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "auto_sync_tick")
    assert_equal({ "class" => "AutoSync::TickJob", "schedule" => "every 5 minutes" }, entry)

    with_zone("UTC") do
      travel_to at(MONDAY, "03:40") do
        acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
        AutoSync::TickJob.perform_now

        assert_equal [ "system", "03:40" ], Run.where(kind: AutoSync::KIND).sole.then { [ it.presence, it.arguments["slot"] ] }
      end
    end
  end

  test "starts the round though what else the look writes down fails, and that failure is told" do
    with_zone("UTC") do
      travel_to at(MONDAY, "03:40") do
        acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
        looks = Doors::Folder::StandingYes.method(:record_ends)
        Doors::Folder::StandingYes.define_singleton_method(:record_ends) { raise "the disk is full" }
        assert_raises(RuntimeError) { AutoSync::TickJob.perform_now }

        assert_equal "03:40", Run.where(kind: AutoSync::KIND).sole.arguments["slot"]
      ensure
        Doors::Folder::StandingYes.define_singleton_method(:record_ends, looks)
      end
    end
  end

  test "keeps the default never before the day itself, for a shift that starts before dawn" do
    with_zone("UTC") do
      shifts = [ Shift.new(weekday: 1, start_time: "00:10", end_time: "04:00") ]

      assert_equal "00:00", AutoSync::Schedule.new(settings(times: []), shifts).before_first_shift(MONDAY)
      assert_equal "00:00", AutoSync::Schedule.new(settings(times: []), shifts).before_earliest_shift
    end
  end

  private
    def settings(enabled: true, times: %w[ 07:40 ], catch_up: true)
      AutoSync::Settings.new({ "enabled" => enabled, "times" => times, "catch_up" => catch_up })
    end

    def schedule(**options)
      AutoSync::Schedule.new(settings(**options), Shift.ordered.to_a)
    end

    def at(date, time)
      Current.zone.parse("#{date.iso8601} #{time}")
    end

    # A round the schedule started on `date` for `time`, as the journal would show it.
    def round(date, time, catch_up: false)
      Run.create!(kind: AutoSync::KIND, status: Run::STATUSES[:succeeded], presence: "system", actor_kind: "system", attempts: 1,
        arguments: { "date" => date.iso8601, "slot" => time, "catch_up" => catch_up })
    end

    # Pins the machine's zone for the block, as a request would read it (B-14), and puts the suite's back.
    def with_zone(zone)
      previous, ENV["TZ"] = ENV["TZ"], zone
      Current.reset
      yield
    ensure
      ENV["TZ"] = previous
      Current.reset
    end
end
