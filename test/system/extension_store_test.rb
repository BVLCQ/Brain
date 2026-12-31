require "application_system_test_case"
require "support/store_fixtures"

# Loja and Instalar in a real browser (P7-06; the owner's picks A of `ext-loja` and `ext-instalar`), by mouse and by keyboard, in both themes.
# The catalog and the repository are the tests' own (StoreFixtures): nothing leaves.
class ExtensionStoreSystemTest < ApplicationSystemTestCase
  include StoreFixtures, PackageFixtures::InBrowser, DiskFixtures

  setup do
    @loaded_before = loaded_now
    read_packages
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  teardown do
    put_back(@loaded_before)
    FileUtils.rm_rf(arriving)
  end

  test "reads the catalog by his press, then installs and turns on by mouse what has nothing more to read" do
    admit { write_connected("pedidos_demo", reads: %w[ tasks ], category: "operations") }
    visit settings_extensions_path
    click_on "Loja"
    assert_text "O Brain ainda não leu o catálogo da comunidade"
    click_on "Ler o catálogo agora"
    assert_selector "#toasts", text: "Catálogo lido: 1 extensão."

    within("[data-store-card=pedidos_demo]") { click_on "Instalar" }
    within("dialog#extension-installation[open]") do
      assert_text "Lê tarefas"
      assert_text HOSTS.first
      click_on "Instalar e ligar"
    end
    assert_selector "#toasts", text: "“Demo pedidos_demo” instalada e ligada."
    within("[data-store-card=pedidos_demo]") { click_on "Instalada · ver" }
    assert_selector "article[data-extension=pedidos_demo] [data-extension-origin=catalog]", text: "da comunidade"
    assert_selector "article[data-extension=pedidos_demo] [data-extension-state=on]"
  end

  test "all by keyboard: l opens the store, r reads, ↵ opens the card's dialog, ⌘↵ installs and then turns on with the skill read" do
    admit { write_package }
    visit settings_extensions_path
    press "l"
    assert_current_path settings_extension_store_path
    press "r"
    assert_selector "#toasts", text: "Catálogo lido: 1 extensão."
    press "k" # the selection stays where it was, on the first of the officials
    assert_selector "[data-store-card=pedidos_demo][data-selected]"
    press :enter
    assert_selector "dialog#extension-installation[open]"
    press :escape
    assert_no_selector "dialog[open]"
    press :enter
    within("dialog#extension-installation[open]") { assert_text "Você pode lê-lo inteiro antes de ligar." }
    until_read
    press :control, :enter
    within("dialog#extension-activation[open]") do
      find("summary", text: "Ler o texto inteiro").send_keys(:enter)
      assert_text "Leia os pedidos da padaria"
    end
    assert_selector "#toasts", text: "ainda desligada", visible: :all
    until_read
    press :control, :enter
    assert_current_path settings_extension_store_path
    assert Brain::Extensions.on?("pedidos_demo")
    press "i"
    assert_current_path settings_extensions_path
  end

  test "refuses in the browser an install whose digest disagrees, and says why" do
    entry = admit
    catalog_answers entries: [ entry.merge("digest" => "sha256:#{"0" * 64}") ]
    visit settings_extension_store_path
    click_on "Ler o catálogo agora"
    within("[data-store-card=pedidos_demo]") { click_on "Instalar" }
    within("dialog#extension-installation[open]") { click_on "Instalar e ligar" }
    assert_selector "#toasts", text: "os arquivos não são os que o catálogo admitiu"
    within("[data-store-card=pedidos_demo]") { assert_link "Instalar" }
    assert_not Extension.exists?(name: "pedidos_demo")
  end

  test "reads well with nothing, with a search that finds nothing, with cards and with the dialog open, in both themes" do
    admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ]) }
    %w[ light dark ].each do |scheme|
      emulate_color_scheme(scheme)
      [ [], @index.values ].each do |entries|
        catalog_answers(entries:)
        acting_as(:owner) { Extension::Catalog.read_now }
        visit settings_extension_store_path
        assert_selector entries.any? ? "[data-store-card=pedidos_demo]" : "[data-store-empty=read]"
        assert_no_axe_violations
      end
      fill_in "Buscar extensões", with: "nadinha"
      click_on "Buscar"
      assert_text "Nada encontrado para “nadinha” na comunidade."
      assert_no_axe_violations
      click_on "Limpar a busca"
      within("[data-store-card=pedidos_demo]") { click_on "Instalar" }
      assert_selector "dialog#extension-installation[open]"
      assert_no_axe_violations
    end
  end

  private
    def press(*keys)
      keyboard = page.driver.browser.action
      modifiers, others = keys.partition { %i[ control shift ].include?(it) }
      modifiers.each { keyboard.key_down(it) }
      keyboard.send_keys(*others)
      modifiers.each { keyboard.key_up(it) }
      keyboard.perform
    end
end
