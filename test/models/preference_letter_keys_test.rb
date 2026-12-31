require "test_helper"

# The keys of one letter (WCAG 2.1.4, P10-02c): on as Brain comes, off or on by the owner alone, and back by the undo.
class PreferenceLetterKeysTest < ActiveSupport::TestCase
  setup { @preference = Preference.current }

  test "is on until the owner turns it off, and on again leaves nothing written" do
    assert @preference.letter_keys?
    before = @preference.export_defaults

    acting_as(:owner) { @preference.set_letter_keys(false) }
    assert_not Preference.current.letter_keys?

    acting_as(:owner) { @preference.set_letter_keys(true) }
    assert Preference.current.letter_keys?
    assert_equal before, Preference.current.export_defaults
  end

  test "records each change with what it was, and nothing when nothing changes" do
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { @preference.set_letter_keys(true) } }
    acting_as(:owner) { @preference.set_letter_keys(false) }
    assert_no_difference(-> { Event.count }) { acting_as(:owner) { @preference.set_letter_keys(false) } }

    assert_equal({ "before" => true, "after" => false }, Event.where(action: "preference_letter_keys_changed").sole.particulars)
  end

  test "undoes a change both ways" do
    acting_as(:owner) { @preference.set_letter_keys(false) }
    acting_as(:owner) { Event.where(action: "preference_letter_keys_changed").last.undo }
    assert Preference.current.letter_keys?

    acting_as(:owner) { Event.where(action: "preference_letter_keys_changed").last.undo }
    assert_not Preference.current.letter_keys?
  end

  test "keeps the folders of the exports and of the copies, and they keep it" do
    acting_as(:owner) do
      @preference.arrange_export_folder("/srv/contadora-demo")
      @preference.set_letter_keys(false)
    end
    assert_equal "/srv/contadora-demo", Export::Defaults.current.folder

    acting_as(:owner) { Preference.current.arrange_export_folder("/srv/outra-demo") }

    assert_not Preference.current.letter_keys?
    assert_equal "/srv/outra-demo", Export::Defaults.current.folder
    acting_as(:owner) { Preference.current.set_letter_keys(true) }
    assert_equal "/srv/outra-demo", Export::Defaults.current.folder
  end

  test "lets the owner and an agent relaying him change it, sends an agent alone to him and refuses an unattended run" do
    acting_as(:relay) { @preference.set_letter_keys(false) }
    assert_not Preference.current.letter_keys?

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Preference.current.set_letter_keys(true, prov: "observado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Preference.current.set_letter_keys(true, prov: "observado") } }
    assert_raises(Brain::Error::GateRequired, "even for what already is") { acting_as(:agent) { Preference.current.set_letter_keys(false, prov: "observado") } }
    assert_not Preference.current.letter_keys?
  end

  test "is not valid with anything else written, and reads it as on" do
    [ "false", 0, true, {} ].each do |written|
      preference = Preference.new(export_defaults: { Preference::LETTER_KEYS => written })
      assert_not preference.valid?, written.inspect
      assert preference.letter_keys?, written.inspect
    end
  end
end
