require "test_helper"

# When the weekly copy is made (Backup::Schedule): once a week at the owner's hour, made up when the computer slept through
# it, by nobody's hand and only into his folder.
class Backup::ScheduleTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, BackupWorkspace

  # The fixtures' week: Sunday at 03:00 is the default.
  SUNDAY = Date.new(2026, 12, 20)

  setup do
    @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new
    @door = acting_as(:owner) { DoorSetting.new(door: "backup").tap(&:turn_on) }
    @door.update_columns(updated_at: SUNDAY - 60)
  end

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "is due from the owner's hour on, in every zone, until a copy is made" do
    %w[ UTC America/Sao_Paulo Pacific/Kiritimati ].each do |zone|
      with_zone(zone) do
        runs = [ made(at(SUNDAY - 7, "03:01")) ]
        assert_not schedule.due?(at(SUNDAY, "02:59")), zone
        assert schedule.due?(at(SUNDAY, "03:00")), zone
        assert schedule.due?(at(SUNDAY + 3, "15:00")), "#{zone}: the computer slept through it"
        runs << made(at(SUNDAY + 3, "15:00"))
        assert_not schedule.due?(at(SUNDAY + 3, "15:05")), zone
        assert_not schedule.due?(at(SUNDAY + 6, "23:59")), zone
        assert schedule.due?(at(SUNDAY + 7, "03:00")), zone
        runs.each(&:delete)
      end
    end
  end

  test "makes one copy after months asleep, not one a week" do
    made(at(SUNDAY - 70, "03:00"))
    assert schedule.due?(at(SUNDAY, "10:00"))
    made(at(SUNDAY, "10:00"))
    assert_not schedule.due?(at(SUNDAY, "10:05"))
  end

  test "is not due while off, nor for an hour before it was turned on or changed" do
    @door.update_columns(updated_at: at(SUNDAY, "09:00"))
    assert_not schedule.due?(at(SUNDAY, "09:05"))
    assert schedule.due?(at(SUNDAY + 7, "03:00"))

    @door.update_columns(updated_at: SUNDAY - 60)
    changed = Backup::Settings.new("weekday" => 7, "time" => "03:00", "keep" => 8, "since" => at(SUNDAY, "09:00").utc.iso8601)
    assert_not Backup::Schedule.new(settings: changed).due?(at(SUNDAY, "09:05"))

    acting_as(:owner) { @door.turn_off }
    assert_not schedule.due?(at(SUNDAY + 7, "03:00"))
    assert_nil schedule.next_at(at(SUNDAY, "02:00"))
  end

  test "tries a failed or canceled one again a day later, never every five minutes" do
    %i[ failed canceled ].each do |status|
      run = made(at(SUNDAY, "03:00"), status:)
      assert_not schedule.due?(at(SUNDAY, "03:05")), status
      assert_not schedule.due?(at(SUNDAY + 1, "02:59")), status
      assert schedule.due?(at(SUNDAY + 1, "03:01")), status
      run.delete
    end
  end

  test "keeps to the wall clock on both sides of a change of the clock" do
    with_zone("America/New_York") do
      spring, autumn = Date.new(2026, 3, 8), Date.new(2026, 11, 1)
      half_past_two = Backup::Settings.new("weekday" => 7, "time" => "02:30", "keep" => 8)
      schedule = Backup::Schedule.new(settings: half_past_two, door: @door)
      @door.updated_at = Date.new(2026, 1, 1)

      assert schedule.due?(at(spring, "12:00")), "an hour that does not exist that day is made up"
      assert_equal 7.days.to_i / 3600, ((schedule.next_slot(at(autumn, "12:00")) - at(autumn, "02:30")) / 3600).round
    end
  end

  test "says when the next one comes, and now when one is due" do
    made(at(SUNDAY - 7, "03:00"))
    now = at(SUNDAY, "02:00")
    assert_equal at(SUNDAY, "03:00"), schedule.next_at(now)
    now = at(SUNDAY, "04:00")
    assert_equal now, schedule.next_at(now)
    made(at(SUNDAY, "03:00"))
    assert_equal at(SUNDAY + 7, "03:00"), schedule.next_at(now)
  end

  test "the look starts the copy as the system, once, into the owner's folder" do
    travel_to at(SUNDAY, "03:00")
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    Preference.current.update!(export_defaults: { "backup" => Preference.current.export_defaults["backup"].except("since") })

    assert_difference -> { Run.where(kind: "backup").count }, 1 do
      2.times { Backup::TickJob.perform_now }
    end
    run = Backup.last_run
    assert_equal [ "system", folder.to_s, Backup::WEEKLY ], [ run.presence, run.arguments["folder"], run.arguments["why"] ]
    assert_equal "sistema", Event.where(action: "run_launched").last.prov
  end

  test "the look starts nothing while off, and clears what a cut copy left" do
    acting_as(:owner) { @door.turn_off }
    left = Backup::Folder.default.prepare.path.join(".brain-backup-parcial-#{Backup.mark.first(8)}-aa11").tap(&:mkpath)
    travel_to at(SUNDAY, "03:00")

    assert_no_difference(-> { Run.count }) { Backup::TickJob.perform_now }
    assert_not_predicate left, :exist?
  end

  test "one made while the clock was years ahead stops no weekly copy" do
    made(at(SUNDAY - 7, "03:00"))
    made(at(SUNDAY, "03:00") + 2.years)

    [ 1, 10, 60 ].each { |weeks| assert schedule.due?(at(SUNDAY + (7 * weeks), "03:00")), "#{weeks} weeks later" }
    made(at(SUNDAY + 7, "03:00"))
    assert_not schedule.due?(at(SUNDAY + 7, "03:05"))
  end

  test "a new folder gets its first copy at the next look, without waiting for the week" do
    made(at(SUNDAY, "03:00"))
    wednesday = at(SUNDAY + 3, "12:00")
    assert_not schedule.due?(wednesday)

    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    assert schedule.on?, "his consent went along with the folder"
    assert schedule.due?(wednesday)
    assert_equal wednesday, schedule.next_at(wednesday)

    made(wednesday, status: :failed)
    assert_not schedule.due?(wednesday + 5.minutes), "one that failed is not tried every five minutes"
    made(wednesday, folder:)
    assert_not schedule.due?(wednesday + 2.days)
    assert schedule.due?(at(SUNDAY + 7, "03:00"))
  end

  test "a folder he had to authorize again gets its first copy at once too, not a week later" do
    made(at(SUNDAY, "03:00"))
    wednesday = at(SUNDAY + 3, "12:00")
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    @door.reload.update_columns(updated_at: wednesday)

    assert schedule.due?(wednesday + 5.minutes)
  end

  test "with no copy anywhere yet, the first waits for his hour" do
    @door.update_columns(updated_at: at(SUNDAY, "09:00"))
    assert_not schedule.due?(at(SUNDAY, "09:05"))
  end

  test "the look clears the folder a canceled copy went to before he changed it, and nothing of a copy under way" do
    parts = ->(folder) { folder.path.children(false).map(&:to_s).grep(/\A\.brain-backup/) }
    choose = ->(path) { acting_as(:owner) { Preference.current.arrange_backup({ "folder" => path.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) } }
    choose.(folder)
    run = acting_as(:owner) { Backup.start_now }
    Backup::Steps.new(run).database
    Backup::TickJob.perform_now
    assert_equal 1, parts.(folder).size, "under way"

    acting_as(:owner) { run.cancel }
    choose.(@workspace.join("outra").tap(&:mkpath))
    Run::Lock.hold(run) { Backup::TickJob.perform_now }
    assert_equal 1, parts.(folder).size, "canceled, with its step still writing"
    Backup::TickJob.perform_now
    assert_empty parts.(folder)
  end

  test "is on the app's schedule" do
    assert_equal({ "class" => "Backup::TickJob", "schedule" => "every 5 minutes" }, YAML.load_file(Rails.root.join("config/recurring.yml"), aliases: true).dig("production", "backup_tick"))
  end

  private
    def schedule = Backup::Schedule.new

    def at(date, time) = Current.zone.parse("#{date.iso8601} #{time}")

    def made(moment, status: :succeeded, folder: Backup::Folder.current)
      Run.create!(kind: "backup", status: Run::STATUSES[status], presence: "system", actor_kind: "system", attempts: 1, arguments: { "folder" => folder.to_s }, created_at: moment)
    end

    def with_zone(zone)
      previous, ENV["TZ"] = ENV["TZ"], zone
      Current.reset
      yield
    ensure
      ENV["TZ"] = previous
      Current.reset
    end
end
