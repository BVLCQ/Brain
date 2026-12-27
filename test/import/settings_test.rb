require "test_helper"
require_relative "import_test_helper"

# The settings of Brain 2 besides the owner, the shifts and the sources (P9-02, spec/09 §1): each comes where Brain has a place for it, with
# nothing turned on, or is named by the gate and the report.
class Brain2Import::SettingsTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "brings the hour of the daily run with Auto-sync off, and says so before his yes and after" do
    folder = with("[runner]\nschedule = \"07:30\"\nmodel = \"modelo-demo\"\n")

    assert_equal({ "auto_sync_off" => 1, "config_left" => 1 }, counted(folder, "set_aside"))
    result = bring(folder)
    assert_equal [ false, [ "07:30" ] ], AutoSync::Settings.current.then { [ it.enabled?, it.times ] }
    assert_equal [ [ "brain.toml: runner.schedule" ], [ "brain.toml: runner.model" ] ], named(result, "auto_sync_off", "config_left")
  end

  test "says nothing of a daily run Brain 2 did not have, and names an hour that does not read" do
    [ "off", "nao-agendar", "" ].each { assert_empty look(with("[runner]\nschedule = \"#{it}\"\n"))["set_aside"], it }

    result = bring(with("[runner]\nschedule = \"cedo\"\n"))
    assert_equal [ [], [ "brain.toml: runner.schedule" ] ], named(result, "auto_sync_off", "config_left")
    assert_empty AutoSync::Settings.current.times
  end

  test "keeps what he chose here before, on or off, and names what stays behind" do
    acting_as(:owner) do
      Preference.current.add_auto_sync_time("06:00")
      Preference.current.change_auto_sync(enabled: true)
      Preference.current.arrange_backup({ "folder" => nil, "weekday" => 3, "time" => "04:00", "keep" => 12 })
      DoorSetting.create!(door: "opportunity_drive", destinations: %w[ pasta-daqui-demo ])
    end
    result = bring(with("[runner]\nschedule = \"07:30\"\n[backup]\nweekday = 5\nkeep = 12\n[oppdrive]\nroot = \"pasta-demo\"\n"))

    assert_equal [ true, [ "06:00" ] ], AutoSync::Settings.current.then { [ it.enabled?, it.times ] }
    assert_equal [ 3, 12 ], Backup::Settings.current.then { [ it.weekday, it.keep ] }
    assert_equal %w[ pasta-daqui-demo ], DoorSetting.sole.destinations
    assert_equal [ [ "brain.toml: runner.schedule", "brain.toml: backup.weekday", "brain.toml: oppdrive.root" ], [] ], named(result, "config_kept", "auto_sync_off")
  end

  test "keeps a choice that is what a new Brain has, and names what stays behind" do
    acting_as(:owner) do
      Preference.current.add_auto_sync_time("06:00")
      Preference.current.remove_auto_sync_time("06:00")
      [ 3, 7 ].each { |weekday| Preference.current.arrange_backup({ "folder" => nil, "weekday" => weekday, "time" => "03:00", "keep" => 8 }) }
      DoorSetting.create!(door: "opportunity_drive")
    end
    result = bring(with("[runner]\nschedule = \"07:30\"\n[backup]\nweekday = 5\nkeep = 12\n[oppdrive]\nroot = \"pasta-demo\"\n"))

    assert_equal [ [], 7, 8, [] ], [ AutoSync::Settings.current.times, *Backup::Settings.current.then { [ it.weekday, it.keep ] }, DoorSetting.sole.destinations ]
    assert_equal [ [ "brain.toml: runner.schedule", "brain.toml: backup.weekday", "brain.toml: backup.keep", "brain.toml: oppdrive.root" ], [] ], named(result, "config_kept", "auto_sync_off")
  end

  test "keeps Auto-sync on with no hour of his own" do
    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    result = bring(with("[runner]\nschedule = \"07:30\"\n"))

    assert_equal [ true, [] ], AutoSync::Settings.current.then { [ it.enabled?, it.times ] }
    assert_equal [ [ "brain.toml: runner.schedule" ] ], named(result, "config_kept")
  end

  test "brings the day and the number of the copies Backup offers, and names the ones it does not" do
    result = bring(with("[backup]\nenabled = false\nweekday = 5\nkeep = 30\n"))

    assert_equal [ 5, 8, "03:00" ], Backup::Settings.current.then { [ it.weekday, it.keep, it.time ] }
    assert_equal [ [ "brain.toml: backup.keep" ], [] ], named(result, "config_left", "config_doors")
    assert_not DoorSetting.exists?
  end

  test "opens no door and chooses no provider that Brain 2 had, and names each" do
    result = bring(with(<<~TOML))
      [backup]
      enabled = true
      [oppdrive]
      enabled = true
      root = "pasta-demo"
      tools = ["mcp__drive__criar"]
      [focus]
      mode = "auto"
      [publish]
      destinations = ["time-demo"]
      [memory]
      engine = "hindsight"
      cloud_llm = true
      llm_provider = "fireworks"
    TOML

    assert_equal [ [ "opportunity_drive", false, %w[ pasta-demo ] ] ], DoorSetting.pluck(:door, :enabled, :destinations)
    assert_not MemorySetup.exists?
    assert_equal [ [ "brain.toml: backup.enabled", "brain.toml: oppdrive.enabled", "brain.toml: oppdrive.tools", "brain.toml: focus.mode", "brain.toml: publish.destinations" ],
      [ "brain.toml: memory.engine", "brain.toml: memory.cloud_llm", "brain.toml: memory.llm_provider" ] ], named(result, "config_doors", "config_memory")
    assert_no_match(/pasta-demo|time-demo|mcp__drive/, result.to_json)
  end

  test "names a folder of the opportunities that is no single line, and what this Brain has no place for" do
    result = bring(with("timezone = \"America/Sao_Paulo\"\n", "[oppdrive]\nenabled = false\nroot = \"pasta\\tdemo\"\n[tui]\nmodel = \"x\"\n[tui.open]\nmd = \"Editor\"\n[[vacations]]\nstart = \"2026-12-20\"\n"))

    assert_equal [ [ "brain.toml: oppdrive.root" ], [ "brain.toml: timezone", "brain.toml: tui.model", "brain.toml: tui.open", "brain.toml: vacations" ] ], named(result, "config_doors", "config_gone")
    assert_not DoorSetting.exists?
  end

  test "keeps the links of the one-pagers, and what was written in their named ranges, in the history" do
    ref = "https://docs.google.com/document/d/documento-demo-123/edit"
    bring(instance([ owner_added, event(5, "area.added", id: "producao", data: { "name" => "Produção" }), event(2, "opportunity.added", id: "OPP-0001", data: { "title" => "Forno novo", "area" => "producao" }),
      event(3, "doc.linked", id: "OPP-0001", by: "agent", data: { "target" => "OPP-0001", "kind" => "one-pager", "ref" => ref }),
      event(4, "doc.synced", id: "OPP-0001", by: "agent", data: { "target" => "OPP-0001", "ref" => ref, "fields" => { "brain:status" => "ideia" } }) ]))

    assert_equal [ [ "OPP-0001", "one-pager", ref ] ], DocLink.pluck(:target_code, :kind, :ref)
    assert_equal({ "brain:status" => "ideia" }, Event.find_by!(action: "v2_doc_synced").particulars.dig("v2", "data", "fields"))
  end

  private
    def with(first = "", rest) = instance([ owner_added ], brain_toml: "#{first}#{BRAIN_TOML}#{rest}")
end
