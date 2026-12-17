require "test_helper"

# Developer mode (N-06, spec/11 §8): off by default; turned on only by the owner with a typed "ok", in person or relayed
# with his own words; turned off by anyone present. Each switch is an event.
class PreferenceTest < ActiveSupport::TestCase
  test "starts with developer mode off" do
    assert_not Preference.current.developer_mode
  end

  test "turns developer mode on with the owner's typed ok, the ASCII spaces at either end trimmed as the gate trims them" do
    [ "ok", " ok", "ok  " ].each do |typed|
      preference = Preference.current
      acting_as(:owner) { preference.turn_on_developer_mode(typed:) }

      assert Preference.current.developer_mode, typed.inspect
      acting_as(:owner) { preference.turn_off_developer_mode }
    end

    assert_equal %w[ preference_developer_mode_enabled preference_developer_mode_disabled ] * 3,
      Event.where(eventable_type: "Preference").order(:id).pluck(:action)
  end

  test "refuses anything but ok, and changes nothing" do
    [ nil, "", "sim", "okay", "o k", "ok ok", "ok ok", "OK", " Ok ", "ok\n", "\tok", "ok\u00a0", "\u0085ok" ].each do |typed|
      assert_raises(Brain::Error::GateRequired, typed.inspect) { acting_as(:owner) { Preference.current.turn_on_developer_mode(typed:) } }
    end

    assert_not Preference.current.developer_mode
    assert_not Preference.exists?
    assert_empty Event.where(eventable_type: "Preference")
  end

  test "takes the relayed ok from the owner's own words, never from the typed field" do
    Current.set(presence: "agent", actor_name: "claude-code", quote: "ok") do
      Preference.current.turn_on_developer_mode(typed: "não")
    end
    assert Preference.current.developer_mode
    assert_equal "ok", Event.where(eventable_type: "Preference").sole.quote

    acting_as(:owner) { Preference.current.turn_off_developer_mode }
    assert_raises(Brain::Error::GateRequired) { acting_as(:relay) { Preference.current.turn_on_developer_mode(typed: "ok") } }
    assert_not Preference.current.developer_mode
  end

  test "refuses an agent alone and nobody's presence, even with ok typed" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { acting_as(who) { Preference.current.turn_on_developer_mode(typed: "ok", **provenance_of(who)) } }
    end

    assert_not Preference.current.developer_mode
  end

  test "turns developer mode off from every presence" do
    PRESENCE_CASES.each_key do |who|
      acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
      acting_as(who) { Preference.current.turn_off_developer_mode(**provenance_of(who)) }

      assert_not Preference.current.developer_mode, who
    end
  end

  test "undoes turning it on by turning it off" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }

    acting_as(:owner) { Event.where(action: "preference_developer_mode_enabled").sole.undo }

    assert_not Preference.current.developer_mode
  end

  test "marks turning it off irreversible, with the reason: turning it on again takes the owner's typed ok (ADR-0003)" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
    acting_as(:owner) { Preference.current.turn_off_developer_mode }

    refusal = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { Event.where(action: "preference_developer_mode_disabled").sole.undo }
    end
    assert_equal "preference_developer_mode_disabled: não se desfaz — para ligar de novo, você digita o ok outra vez", refusal.message
    assert_not Preference.current.developer_mode
  end
end
