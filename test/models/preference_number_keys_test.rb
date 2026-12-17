require "test_helper"

# Atalhos (O-09): the owner gives any page a number key, takes it away, or gives it back to Brain's default, and a key he
# set never moves when extensions come and go.
class PreferenceNumberKeysTest < ActiveSupport::TestCase
  include TestExtension

  setup { @preference = Preference.current }

  test "gives a Core page a key of the owner's, and the page that had it by default loses it" do
    acting_as(:owner) { @preference.set_number_key("decisoes", "7") }

    assert_equal({ "decisoes" => "7" }, @preference.reload.number_keys)
    assert_equal [ "7", nil ], [ number_of("decisoes"), number_of("pessoas") ]
    assert_equal "7", entry("pessoas").default
  end

  test "clears a page's key, a Core page's included, and gives it back to Brain's default" do
    acting_as(:owner) { @preference.set_number_key("inicio", nil) }
    assert_nil number_of("inicio")
    assert_equal({ "inicio" => nil }, @preference.reload.number_keys)

    acting_as(:owner) { @preference.reset_number_key("inicio") }
    assert_equal "1", number_of("inicio")
    assert_empty @preference.reload.number_keys
  end

  test "moves a key the owner had given another page, so no two pages share one" do
    acting_as(:owner) { @preference.set_number_key("decisoes", "8") }
    acting_as(:owner) { @preference.set_number_key("conquistas", "8") }

    assert_equal({ "decisoes" => nil, "conquistas" => "8" }, @preference.reload.number_keys)
    assert_equal [ nil, "8" ], [ number_of("decisoes"), number_of("conquistas") ]
  end

  test "undoes a change back to the keys as they were" do
    acting_as(:owner) { @preference.set_number_key("decisoes", "7") }
    acting_as(:owner) { Event.where(action: "preference_number_keys_changed").last.undo }

    assert_empty @preference.reload.number_keys
    assert_equal "7", number_of("pessoas")
  end

  test "records nothing for a change that changes nothing" do
    acting_as(:owner) { @preference.set_number_key("pessoas", "9") }

    assert_no_difference -> { Event.count } do
      acting_as(:owner) { @preference.set_number_key("pessoas", "9") }
    end
  end

  test "refuses a page the menu does not list, and a number that is not a key" do
    [ "nada", "", "1" * 61 ].each do |page|
      assert_raises(Brain::Error::Validation, page) { acting_as(:owner) { @preference.set_number_key(page, "8") } }
    end
    [ "10", "a", "١", " 8 " ].each do |number|
      error = assert_raises(Brain::Error::Validation, number) { acting_as(:owner) { @preference.set_number_key("decisoes", number) } }
      assert_equal "number", error.details[:field]
    end
    assert_empty Preference.current.number_keys
  end

  test "lets the owner and an agent relaying him change keys, sends an agent alone to him and refuses an unattended run" do
    acting_as(:relay) { @preference.set_number_key("decisoes", "8") }
    assert_equal "8", number_of("decisoes")

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { @preference.reload.set_number_key("decisoes", "9", prov: "observado") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { @preference.reload.set_number_key("decisoes", "9", prov: "observado") } }
    assert_equal({ "decisoes" => "8" }, @preference.reload.number_keys)
  end

  test "keeps a key the owner set for an extension's page while the extension is off, and gives it back when it returns" do
    turn_on_test_extension
    assert_equal "8", number_of("batches")
    acting_as(:owner) { @preference.set_number_key("batches", "0") }
    @preference = Preference.current
    assert_equal "0", number_of("batches")

    turn_off_test_extension
    assert_nil entry("batches")
    assert_equal({ "batches" => "0" }, @preference.reload.number_keys)
    assert_not_includes Nav.entries(owner_keys: @preference.number_keys).filter_map(&:number), "0", "no page takes the key while its page is away"
    acting_as(:owner) { @preference.reset_number_key("decisoes") }

    turn_on_test_extension
    assert_equal "0", number_of("batches")
  end

  private
    def entry(page)
      Nav.entries(owner_keys: Preference.current.number_keys).find { it.key == page }
    end

    def number_of(page)
      entry(page)&.number
    end
end
