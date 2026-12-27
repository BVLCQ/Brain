require "test_helper"

# Auto-sync's settings (P4-11a; spec/07 §5) and the owner's writes to them on Rotina (Preference): the switches, the times,
# each the owner's in person or relayed, never an agent alone and never the routine itself; each change an event whose undo
# puts the settings back; and the bag's shape, judged so a malformed one never reaches the schedule.
class AutoSync::SettingsTest < ActiveSupport::TestCase
  test "reads a fresh install's settings as off, catching up once when on, with no time of its own" do
    settings = AutoSync::Settings.new({})
    assert_not settings.enabled?
    assert settings.catch_up?
    assert_empty settings.times
    assert_equal({ "enabled" => false, "catch_up" => true, "times" => [] }, settings.state)
    assert_equal settings.state, AutoSync::Settings.current.state, "no preference row yet reads the same"
  end

  test "keeps only the valid times, each once and in order, and reads the switches as booleans" do
    settings = AutoSync::Settings.new({ "enabled" => true, "catch_up" => false, "times" => [ "13:00", "07:40", "07:40", "7:00", "25:00", "07:60", 12, nil, "07:40\u2028" ] })

    assert settings.enabled?
    assert_not settings.catch_up?
    assert_equal %w[ 07:40 13:00 ], settings.times
    assert_not AutoSync::Settings.new({ "enabled" => "true" }).enabled?, "a string is not on"
    assert AutoSync::Settings.new({ "enabled" => true }).catch_up?, "catch-up stays on unless said off"
  end

  test "takes the blocks of closed tasks out unless he said not to, and keeps that only once he did" do
    assert AutoSync::Settings.new({}).remove_closed?
    assert AutoSync::Settings.new({ "remove_closed" => nil }).remove_closed?
    off = AutoSync::Settings.new({ "enabled" => true }).with(remove_closed: false)
    assert_not off.remove_closed?
    assert_equal({ "enabled" => true, "catch_up" => true, "times" => [], "remove_closed" => false }, off.state)
    assert_not off.with(enabled: false, times: %w[ 07:40 ]).remove_closed?, "another change leaves it off"
    assert_not off.with(remove_closed: true).state.key?("remove_closed"), "on, it reads as a row from before it existed"
    assert AutoSync::Settings.valid?(off.state)
    assert_not AutoSync::Settings.valid?({ "remove_closed" => "false" })
  end

  test "changes some of the settings with `with`, leaving the rest" do
    settings = AutoSync::Settings.new({ "enabled" => true, "times" => [ "07:40" ] })

    assert_equal [ true, false, %w[ 07:40 ] ], settings.with(catch_up: false).then { [ it.enabled, it.catch_up, it.times ] }
    assert_equal [ false, true, %w[ 12:00 ] ], settings.with(enabled: false, times: %w[ 12:00 ]).then { [ it.enabled, it.catch_up, it.times ] }
    assert_equal settings.state, settings.with(enabled: nil, catch_up: nil).state
  end

  test "judges whether a bag is one Brain may keep" do
    assert AutoSync::Settings.valid?({})
    assert AutoSync::Settings.valid?({ "enabled" => true, "catch_up" => false, "times" => %w[ 07:40 13:00 ] })
    assert AutoSync::Settings.valid?({ "enabled" => nil })

    [ nil, [], "x", { "other" => 1 }, { "enabled" => "true" }, { "times" => "07:40" }, { "times" => [ "7:00" ] }, { "times" => [ "07:40", "07:40" ] },
      { "times" => Array.new(13) { |i| format("%02d:00", i) } } ].each do |bag|
      assert_not AutoSync::Settings.valid?(bag), bag.inspect
    end
  end

  test "refuses to save a bag that is not settings" do
    preference = acting_as(:owner) { Preference.current.tap { it.change_auto_sync(enabled: true) } }

    preference.auto_sync = { "enabled" => "yes" }
    assert_not preference.valid?
    assert_equal [ "Auto-sync não é válido" ], preference.errors.full_messages
    assert_raises(ActiveRecord::RecordInvalid) { preference.update!(auto_sync: { "times" => "07:40" }) }
  end

  test "turns Auto-sync on and off, and its catch-up, each as an event whose undo puts the setting back" do
    preference = Preference.current
    acting_as(:owner) { preference.change_auto_sync(enabled: true) }

    assert AutoSync::Settings.current.enabled?
    assert_equal({ "before" => { "enabled" => false, "catch_up" => true, "times" => [] }, "after" => { "enabled" => true, "catch_up" => true, "times" => [] } },
      Event.find_by(action: "preference_auto_sync_changed").particulars)
    assert_equal [ "owner", "declarado", "painel" ], Event.find_by(action: "preference_auto_sync_changed").then { [ it.presence, it.prov, it.source ] }

    acting_as(:owner) { Event.find_by(action: "preference_auto_sync_changed").undo }
    assert_not AutoSync::Settings.current.enabled?

    acting_as(:relay) { preference.change_auto_sync(catch_up: false) }
    assert_not AutoSync::Settings.current.catch_up?
    assert_equal [ "agent", "pode registrar" ], Event.where(action: "preference_auto_sync_changed").last.then { [ it.presence, it.quote ] }
  end

  test "records nothing when nothing would change" do
    assert_no_difference -> { Event.count } do
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: false) }
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: nil, catch_up: nil) }
    end
    assert_not Preference.exists?
  end

  test "adds a time once, in order, up to twelve, and takes one away" do
    acting_as(:owner) { Preference.current.add_auto_sync_time("13:00") }
    acting_as(:owner) { Preference.current.add_auto_sync_time(" 07:40 ") }

    assert_equal %w[ 07:40 13:00 ], AutoSync::Settings.current.times
    assert_equal({ "before" => { "enabled" => false, "catch_up" => true, "times" => [ "13:00" ] },
      "after" => { "enabled" => false, "catch_up" => true, "times" => %w[ 07:40 13:00 ] } }, Event.where(action: "preference_auto_sync_changed").last.particulars)

    acting_as(:owner) { Event.where(action: "preference_auto_sync_changed").last.undo }
    assert_equal %w[ 13:00 ], AutoSync::Settings.current.times

    acting_as(:owner) { Preference.current.remove_auto_sync_time("13:00") }
    assert_empty AutoSync::Settings.current.times

    acting_as(:owner) { 12.times { |i| Preference.current.add_auto_sync_time(format("%02d:30", i)) } }
    assert_equal 12, AutoSync::Settings.current.times.size
  end

  test "refuses a time that is not one, one already there, a thirteenth, and a time never set, changing nothing" do
    preference = -> { Preference.current }
    [ "", " ", "7:00", "07:0", "25:00", "07:60", "0740", "07:40:00", "ab:cd", "07:\u202940", "07:\u008540", "x" * 5, "x" * 6 ].each do |time|
      error = assert_raises(Brain::Error::Validation, time.inspect) { acting_as(:owner) { preference[].add_auto_sync_time(time) } }
      assert_equal "preference_auto_sync_changed: '#{time.to_s.squish.first(20)}' não é um horário — use HH:MM, de 00:00 a 23:59", error.message
    end

    acting_as(:owner) { preference[].add_auto_sync_time("07:40") }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { preference[].add_auto_sync_time("07:40") } }
    assert_equal "preference_auto_sync_changed: 07:40 já está na lista", error.message
    acting_as(:owner) { 11.times { |i| preference[].add_auto_sync_time(format("%02d:30", i)) } }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { preference[].add_auto_sync_time("23:00") } }
    assert_equal "preference_auto_sync_changed: no máximo 12 horários", error.message

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { preference[].remove_auto_sync_time("23:59") } }
    assert_equal "preference_auto_sync_changed: 23:59 não está na lista", error.message
    assert_equal 12, AutoSync::Settings.current.times.size
    assert_equal 12, Event.where(action: "preference_auto_sync_changed").count, "only the changes that happened"
  end

  test "keeps the settings the owner's: a relay with his words may change them, an agent alone is sent to his gate, the routine and the system may not" do
    Current.set(presence: "agent", actor_name: "claude-code", quote: "roda às sete") { Preference.current.add_auto_sync_time("07:00") }
    assert_equal %w[ 07:00 ], AutoSync::Settings.current.times

    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence, system: Brain::Error::GateRequired }.each do |who, refusal|
      [ -> { Preference.current.change_auto_sync(enabled: true) }, -> { Preference.current.add_auto_sync_time("08:00") },
        -> { Preference.current.remove_auto_sync_time("07:00") } ].each do |call|
        assert_no_difference -> { Event.count } do
          assert_raises(refusal, "#{who} #{call}") { acting_as(who, &call) }
        end
      end
    end
    assert_equal %w[ 07:00 ], AutoSync::Settings.current.times
    assert_not AutoSync::Settings.current.enabled?
  end
end
