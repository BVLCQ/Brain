require "application_system_test_case"
require "support/store_fixtures"

# Installing from a folder of his in a real browser (P7-06b; the owner's pick A of `ext-instalar`), by mouse and by keyboard, in both themes and
# on a phone. The folder is the tests' own, and nothing leaves.
module OffersInBrowser
  extend ActiveSupport::Concern
  include StoreFixtures, PackageFixtures::InBrowser, DiskFixtures

  FIELD = "Endereço da pasta neste computador, ou endereço https do repositório"

  included do
    setup do
      @loaded_before = loaded_now
      read_packages
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
    end

    teardown do
      put_back(@loaded_before)
      FileUtils.rm_rf([ arriving, offered ])
    end

    test "reads well with a refusal and with the dialog open, in both themes" do
      folder = his { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
      %w[ light dark ].each do |scheme|
        emulate_color_scheme(scheme)
        visit settings_extensions_path
        fill_in FIELD, with: "pedidos_demo"
        click_on "Ler e mostrar"
        assert_selector "[data-offer-refusal]", text: "desde o começo do disco"
        assert_no_axe_violations
        fill_in FIELD, with: folder.to_s
        click_on "Ler e mostrar"
        assert_selector "dialog#extension-offer[open]"
        assert_no_axe_violations
        assert_equal 0, evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
      end
    end
  end

  private
    def his
      here, @packages = @packages, @repositories.join("do dono").tap(&:mkpath)
      yield
    ensure
      @packages = here
    end
end

class ExtensionOffersSystemTest < ApplicationSystemTestCase
  include OffersInBrowser

  test "shows what the folder has, then installs and turns it on by mouse, marked as local" do
    folder = his { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    visit settings_extensions_path
    fill_in FIELD, with: folder.to_s
    click_on "Ler e mostrar"
    within("dialog#extension-offer[open]") do
      assert_text "Local, não listada: ninguém conferiu esta extensão."
      assert_text "Lê tarefas"
      click_on "Instalar e ligar"
    end
    assert_selector "#toasts", text: "“Demo pedidos_demo” instalada e ligada."
    assert_selector "article[data-extension=pedidos_demo] [data-extension-origin=local]", text: "local, não listada"
    assert_selector "article[data-extension=pedidos_demo] [data-extension-state=on]"
  end

  test "all by keyboard: ↵ reads, Esc closes with nothing installed, ⌘↵ installs, and a refusal gives the field back as it was" do
    folder = his { write_package }
    visit settings_extensions_path
    find_field(FIELD).send_keys(@repositories.to_s, :enter)
    assert_selector "[data-offer-refusal]", text: "Essa pasta não é a de uma extensão"
    assert_field FIELD, with: @repositories.to_s, focused: true

    2.times do |time|
      find_field(FIELD).then { |field| field.set("") && field.send_keys(folder.to_s, :enter) }
      assert_selector "dialog#extension-offer[open]"
      next press(:control, :enter) if time == 1

      press(:escape)
      assert_no_selector "dialog[open]"
      assert_not Extension.exists?(name: "pedidos_demo")
    end
    within("dialog#extension-activation[open]") { assert_text "Ler o texto inteiro" }
    assert Extension.exists?(name: "pedidos_demo")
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

class ExtensionOffersMobileSystemTest < MobileSystemTestCase
  include OffersInBrowser
end
