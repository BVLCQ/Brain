require "test_helper"

# The backup's settings and the owner's writes to them (Backup::Settings, Preference#change_backup; Brain 2's #235): his in
# person alone, the undo included; every other voice is refused, whatever it says, and no command names a folder.
class Backup::SettingsTest < ActiveSupport::TestCase
  include BackupWorkspace

  setup { @machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new }

  teardown do
    Health::Checks.machine.remove
    Health::Checks.machine = @machine
  end

  test "reads a fresh install as Sundays at 03:00, eight copies, in the default folder" do
    settings = Backup::Settings.current

    assert_equal({ "folder" => nil, "weekday" => 7, "time" => "03:00", "keep" => 8 }, settings.state)
    assert_predicate Backup::Folder.current, :default?
    assert_nil settings.since
  end

  test "reads a malformed bag as the defaults, and lets none be saved" do
    [ nil, "x", [], { "weekday" => 0, "time" => "25:00", "keep" => 3 } ].each { assert_equal Backup::Settings.new({}).state, Backup::Settings.new(it).state, it.inspect }

    good = { "weekday" => 1, "time" => "07:40", "keep" => 4 }
    assert Backup::Settings.valid?(good)
    assert Backup::Settings.valid?(nil)
    [ "x", good.merge("outra" => 1), good.merge("folder" => "copias"), good.merge("folder" => 3), good.merge("folder" => "/#{"a" * 2_000}"), good.merge("weekday" => 8),
      good.merge("weekday" => "1"), good.merge("time" => "7:40"), good.merge("time" => "07:40\u2028"), good.merge("time" => nil), good.merge("keep" => 5), good.merge("since" => 1) ].each do |bag|
      assert_not Backup::Settings.valid?(bag), bag.inspect
      assert_not Preference.new(export_defaults: { "backup" => bag }).valid?, bag.inspect
    end
  end

  test "keeps what the owner chose, as one event with no secret, and the undo puts it back" do
    change folder: folder.to_s, weekday: "3", time: "12:30", keep: "4"

    event = Event.find_by!(action: "preference_backup_changed")
    assert_equal [ folder.to_s, 3, "12:30", 4 ], Backup::Settings.current.then { [ it.folder, it.weekday, it.time, it.keep ] }
    assert_equal({ "folder" => nil, "weekday" => 7, "time" => "03:00", "keep" => 8 }, event.particulars["before"])
    assert_equal [ "owner", "declarado", "painel" ], [ event.presence, event.prov, event.source ]

    acting_as(:owner) { event.undo }
    assert_equal Backup::Settings.new({}).state, Backup::Settings.current.state
  end

  test "keeps the other export defaults" do
    Preference.current.update!(export_defaults: { "outro" => 1 })
    change keep: "12"

    assert_equal 1, Preference.current.export_defaults["outro"]
  end

  test "records nothing when nothing changes" do
    change
    assert_equal 0, Event.where(action: "preference_backup_changed").count
  end

  test "moves the schedule's start only when the day or the time changes" do
    travel_to Time.utc(2026, 12, 22, 12)
    change keep: "4"
    assert_nil Backup::Settings.current.since

    change keep: "4", weekday: "2"
    first = Backup::Settings.current.since
    assert_equal "2026-12-22T12:00:00Z", first

    travel 1.hour
    change keep: "8", weekday: "2"
    assert_equal first, Backup::Settings.current.since
  end

  test "refuses every voice but the owner's own, for the change and for its undo" do
    change folder: folder.to_s
    event = Event.find_by!(action: "preference_backup_changed")

    %i[ relay agent unattended system ].each do |who|
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Preference.current.change_backup(folder: @workspace.to_s, weekday: "1", time: "01:00", keep: "4") } }
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Preference.current.arrange_backup({ "folder" => @workspace.to_s, "weekday" => 1, "time" => "01:00", "keep" => 4 }) } }
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { event.undo } }
    end
    assert_equal folder.to_s, Backup::Settings.current.folder
  end

  test "refuses a day, a time or a number that is not one, and a folder that takes no copy, changing nothing" do
    [ { weekday: "0" }, { weekday: "domingo" }, { weekday: nil }, { time: "24:00" }, { time: nil }, { keep: "5" }, { keep: "-1" }, { keep: "" } ].each do |change|
      error = assert_raises(Backup::Refused, change.inspect) { change(**change) }
      assert_equal :settings_invalid, error.reason
    end
    assert_raises(Backup::Refused) { change folder: "copias" }
    assert_not Preference.exists?
  end

  private
    def change(folder: "", weekday: "7", time: "03:00", keep: "8")
      acting_as(:owner) { Preference.current.change_backup(folder:, weekday:, time:, keep:) }
    end
end
