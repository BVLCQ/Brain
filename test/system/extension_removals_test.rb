require "application_system_test_case"
require "support/store_fixtures"

# Remover… in a real browser (P7-06e; the owner's pick B of `ext-instaladas`), by mouse and by keyboard, in both themes and on a phone.
module RemovalsInBrowser
  extend ActiveSupport::Concern
  include StoreFixtures, PackageFixtures::InBrowser

  included do
    setup do
      @loaded_before = loaded_now
      read_packages
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      installed("pedidos_demo") { write_records }
      installed("fornadas_demo") { write_package("fornadas_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" }, "declarative" => {} }) }
      turn_on_package
      acting_as(:owner) { 2.times { add_order } }
    end

    teardown do
      put_back(@loaded_before)
      FileUtils.rm_rf([ arriving, offered ])
    end

    test "reads well, with what depends on it named, in both themes" do
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        open_dialog
        assert_selector "[data-removal-dependents]", text: "“Demo fornadas_demo” precisa de “Demo pedidos_demo”"
        assert_checked_field "Exportar os registros antes, em página HTML e em Markdown"
        assert_no_axe_violations
        assert_operator evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, "nothing runs off the side"
      end
      within("dialog#extension-removal") { click_on "Remover as duas" }
      assert_selector "#toasts", text: "brain-records-pedidos_demo.html"
      assert_no_selector "article[data-extension=pedidos_demo], article[data-extension=fornadas_demo]"
      assert_equal 2, ExtensionRecord.count
    end
  end

  private
    def open_dialog
      visit settings_extensions_path
      within("article[data-extension=pedidos_demo]") { click_on "Remover “Demo pedidos_demo”…" }
      assert_selector "dialog#extension-removal[open]"
    end

    def installed(name)
      here, @packages = @packages, @repositories.join("do dono").tap(&:mkpath)
      yield
      from, @packages = @packages.join(name), here
      in_person { Extension::Offer.take(from.to_s).then { it.installation(shown: it.shown).call } }
    end
end

class ExtensionRemovalsSystemTest < ApplicationSystemTestCase
  include RemovalsInBrowser

  test "by keyboard: Esc closes with nothing removed, and ⌘↵ removes with the box as he left it" do
    open_dialog
    press(:escape)
    assert_no_selector "dialog[open]"
    assert Extension.exists?(name: "pedidos_demo")

    open_dialog
    uncheck "Exportar os registros antes, em página HTML e em Markdown"
    until_read
    press(:control, :enter)
    assert_selector "#toasts", text: "removidas."
    assert_equal 0, Export.count
    assert_not Extension.exists?(name: "pedidos_demo")
  end

  private
    def press(*keys)
      keyboard = page.driver.browser.action
      keyboard.key_down(:control) if keys.include?(:control)
      keyboard.send_keys(*keys.without(:control))
      keyboard.key_up(:control) if keys.include?(:control)
      keyboard.perform
    end
end

class ExtensionRemovalsMobileSystemTest < MobileSystemTestCase
  include RemovalsInBrowser
end
