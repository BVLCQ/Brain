require "application_system_test_case"
require "support/package_fixtures"

# Configurações › Extensões in a real browser (P3-14), with the test-only `batches` extension: the cards by category
# (pick B), the chain dialog (pick A of `ext-cadeia`), the before-and-after dialog (pick B of `ext-desligar`) and the
# page that says an area is off (pick A of `ext-off`), by mouse and by keyboard, in both themes.
class ExtensionsTest < ApplicationSystemTestCase
  include TestExtension, PackageFixtures, NativeFixtures

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "turns the extension off and on by mouse: the counted item, its records and its door's consent leave and return" do
    visit settings_extensions_path
    within("article[data-extension=batches]") { click_on "Ligar Fornadas" }

    within("dialog#extension-activation[open]") do
      assert_text "Ligar Fornadas"
      assert_selector "[data-extension-permissions] li", text: "Lê tarefas"
      check "Dar o meu consentimento: Quadro de fornadas"
      click_on "Ligar"
    end
    assert_selector "#toasts", text: "Fornadas ligada · 1 item voltou para a Revisão"
    assert_selector "article[data-extension=batches] [data-extension-door=batch_board]", text: "Quadro de fornadas · consentida"

    within("article[data-extension=batches]") { click_on "Desligar Fornadas" }
    within("dialog#extension-deactivation[open]") do
      assert_selector "[data-extension-column=now]", text: /Fornadas\s+ligada/
      assert_selector "[data-extension-column=after]", text: /Fornadas\s+desligada/
      assert_text "1 item espera você"
      assert_text "BATCH-0003"
      click_on "Desligar"
    end
    assert_selector "#toasts", text: "1 item saiu da Revisão e volta quando você ligar."

    visit reviews_path
    assert_no_selector "[data-review=BATCH-0003]"

    visit "/fornadas/BATCH-0002"
    assert_selector "[data-extension-off=batches] h2", text: "Esta área vem da extensão Fornadas, que está desligada."
    click_on "Ligar Fornadas"

    assert_current_path "/fornadas/BATCH-0002"
    assert_selector "#toasts", text: "Quadro de fornadas volta com o consentimento de antes"
    assert_selector "[data-batch=BATCH-0002]", text: "Broa de milho"
    visit reviews_path
    assert_selector "[data-review=BATCH-0003]"
  end

  test "turns the extension on by keyboard: j/k walk the cards, ↵ presses the switch, Esc cancels, ⌘↵ confirms from a field" do
    visit settings_extensions_path
    assert_selector "article[data-extension][data-selected]", count: 1
    press "j" until find("article[data-extension][data-selected]")["data-extension"] == "batches"
    press :enter

    assert_selector "dialog#extension-activation[open]"
    press :escape
    assert_no_selector "dialog[open]"
    assert_current_path settings_extensions_path

    visit new_settings_extension_activation_path("batches")
    assert_selector "dialog#extension-activation[open]"
    find("#consent-batch_board").send_keys(:space)
    assert_selector "#consent-batch_board:checked:focus"
    until_read
    press :control, :enter

    assert_selector "#toasts", text: "Fornadas ligada"
    assert Brain::Extensions.on?("batches")
    assert DoorSetting.find_by!(door: "batch_board").open?, "⌘↵ from the consent's checkbox sends it"
  end

  test "reads a package's skill whole with v before Ligar, and again on Agentes before Conectar" do
    write_package(body: "Leia os pedidos.\n\n#{"Confira cada linha do quadro de fornadas. " * 60}\n\nFim do texto.")
    Brain::Extensions::Declarative::Loader.new(Brain::Extensions.registry, @packages).load

    visit settings_extensions_path
    within("article[data-extension=pedidos_demo]") do
      assert_text "Traz 1 skill, um texto que o agente segue: pedidosdemo"
      find("[role=switch]").click
    end
    within("dialog#extension-activation[open]") do
      assert_no_text "Fim do texto."
      press "v"
      assert_text "Fim do texto."
      click_on "Ligar"
    end
    assert_selector "article[data-extension=pedidos_demo] [data-extension-state=on]"

    @harness_machine.install_cli.install("codex")
    visit settings_agents_path(agente: "codex")
    assert_no_text "Fim do texto."
    press "v"
    within("[data-agent-skill=pedidos_demo]") { assert_text "Fim do texto." }
    assert_no_axe_violations

    write_package(body: "Outro texto.")
    Brain::Extensions.registry.forget("pedidos_demo")
    Brain::Extensions::Declarative::Loader.new(Brain::Extensions.registry, @packages).load
    visit settings_extensions_path
    within("article[data-extension=pedidos_demo]") { click_on "Ler o texto novo" }
    within("dialog#extension-activation[open]") do
      press "v"
      assert_text "Outro texto."
      assert_no_axe_violations
      until_read
      press :meta, :enter
    end
    assert_selector "#toasts", text: "Texto novo de Demo pedidos_demo aceito"
    assert_no_selector "article[data-extension=pedidos_demo] [data-extension-error]"
  end

  # P7-03b: a native's, from its row on Modo desenvolvedor and back to it, in both themes.
  test "opens a native's network over the natives' screen, in words that promise only what goes through Brain" do
    declared = { "egress" => PackageFixtures::HOSTS, "credential" => PackageFixtures::HOSTS.first, "title" => "Bloco do forno" }
    write_native "bloco_do_forno", manifest: declared
    Brain::Extensions.registry.add(Brain::Extensions::Manifest.parse({ "name" => "bloco_do_forno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.merge(declared)))
    Extension.create!(name: "bloco_do_forno", version: "1.0.0", kind: "native_local", enabled: true)

    %w[ light dark ].each do |scheme|
      emulate_color_scheme(scheme)
      visit settings_developer_mode_path
      within("li[data-native=bloco_do_forno]") { assert_text "ainda sem o seu sim" }
      assert_no_axe_violations
      within("li[data-native=bloco_do_forno]") { click_on "Ver a rede" }
      within("dialog#extension-network[open]") { assert_text "o código dela pode se conectar sozinho a qualquer endereço" }
      assert_no_axe_violations
      until_read
      press :control, :enter
      within("dialog#gate-dialog[open]") { assert_text "sai sem aparecer lá" }
      assert_no_axe_violations
      press :escape
      assert_no_selector "dialog#gate-dialog[open]"
      press :escape
      assert_no_selector "dialog[open]"
      assert_current_path settings_developer_mode_path
    end
  end

  # P7-03b: by the card's button, then all by keyboard, in both themes.
  test "opens an extension's own network on his typed yes, gives it a key and takes both back" do
    write_connected
    Brain::Extensions::Declarative::Loader.new(Brain::Extensions.registry, @packages).load
    turn_on_package

    visit settings_extensions_path
    within("article[data-extension=pedidos_demo]") do
      assert_text "ainda sem o seu sim"
      click_on "Ver a rede"
    end
    within("dialog#extension-network[open]") { PackageFixtures::HOSTS.each { assert_text it } }
    assert_no_axe_violations
    until_read
    press :control, :enter
    within("dialog#gate-dialog[open]") do
      PackageFixtures::HOSTS.each { assert_text it }
      assert_no_axe_violations
      fill_in "Digite ok para confirmar", with: "ok"
      until_read
      press :control, :enter
    end

    assert_selector "dialog#extension-network[open] [data-extension-network=allowed]"
    fill_in "Colar a chave", with: "chave-demo-pedidos-0001"
    until_read
    press :control, :enter
    assert_selector "dialog#extension-network[open] [data-extension-key=set]"
    %w[ light dark ].each do |scheme|
      emulate_color_scheme(scheme)
      visit settings_extension_network_path("pedidos_demo")
      assert_selector "dialog#extension-network[open] [data-extension-key=set]"
      assert_no_axe_violations
    end
    assert_equal "", find_field("Colar a chave").value

    find("dialog#extension-network h2").click
    until_read
    press "x"
    assert_selector "dialog#extension-network[open] [data-extension-key=missing]"
    until_read
    press "f"
    assert_selector "dialog#extension-network[open] [data-extension-network=asked]"
    press :escape
    assert_no_selector "dialog[open]"
    assert_current_path settings_extensions_path
  end

  test "opens the off page's Ligar with l and goes back to Início with Esc" do
    visit "/fornadas"
    assert_selector "[data-extension-off=batches] h2", text: "Esta área vem da extensão Fornadas, que está desligada."
    press "l"
    assert_selector "dialog#extension-activation[open]", text: "Ligar Fornadas"
    press :escape
    assert_current_path "/fornadas"

    press :escape
    assert_current_path "/"
  end

  test "closes the activity drawer with Esc on the off page and stays there; the next Esc goes back (keyboard.md)" do
    visit "/fornadas"
    assert_selector "[data-extension-off=batches] h2", text: "Esta área vem da extensão Fornadas, que está desligada."

    press "`"
    assert_selector "#activity-toggle:checked", visible: :all
    execute_script "window.leftBy = null; addEventListener('turbo:visit', (event) => window.leftBy ||= event.detail.url)"
    press :escape
    assert_no_selector "#activity-toggle:checked", visible: :all
    assert_nil evaluate_script("window.leftBy"), "one Esc closes the drawer only"
    assert_current_path "/fornadas"
    assert_selector "[data-extension-off=batches]"

    press :escape
    assert_current_path "/"
  end

  test "closes the jump menu opened over the activity drawer first, then the drawer, then goes back, one Esc each" do
    visit "/fornadas"
    assert_selector "[data-extension-off=batches]"
    press "`"
    assert_selector "#activity-toggle:checked", visible: :all
    press :control, "k"
    assert_selector "dialog#jump[open]"
    execute_script "window.leftBy = null; addEventListener('turbo:visit', (event) => window.leftBy ||= event.detail.url)"

    press :escape
    assert_no_selector "dialog#jump[open]"
    assert_selector "#activity-toggle:checked", visible: :all
    press :escape
    assert_no_selector "#activity-toggle:checked", visible: :all
    assert_nil evaluate_script("window.leftBy"), "two Esc close the menu and the drawer, and nothing else"

    press :escape
    assert_current_path "/"
  end

  test "lets Esc act as on the page when the shell menu was left checked and the window grew past 900 px (keyboard.md §4)" do
    visit "/fornadas"
    assert_selector "[data-extension-off=batches]"
    page.driver.browser.manage.window.resize_to(600, 800)
    click_button "Abrir o menu"
    assert_selector "#shell-menu:checked", visible: :all

    page.driver.browser.manage.window.resize_to(*self.class::DESKTOP)
    assert_selector "#shell-menu:checked", visible: :all, wait: 0
    press :escape

    assert_current_path "/"
  ensure
    page.driver.browser.manage.window.resize_to(*self.class::DESKTOP)
  end

  # Live updates (P2-14): an agent's write elsewhere refreshes the open page by morphing; the dialog the owner opened
  # stays open with what he ticked, the "ok" he is typing in the typed consent gate stays, and the card j selected stays
  # selected.
  test "keeps an open dialog, its ticked consent, the typed ok and the selected card through a live refresh" do
    visit new_settings_extension_activation_path("batches")
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    within("dialog#extension-activation[open]") { check "Dar o meu consentimento: Quadro de fornadas" }
    mark_the_page
    badge = ReviewQueue.new.total

    until_refreshed { Current.set(presence: "agent", actor_name: "claude-code") { Question.ask(text: "A broa sai às sete?", prov: "observado", source: "SRC-0007") } }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 1).to_s, visible: :all }
    assert_selector "dialog#extension-activation[open]"
    assert find_field("Dar o meu consentimento: Quadro de fornadas").checked?
    assert_same_page

    visit settings_extensions_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    press "j"
    selected = find("article[data-extension][data-selected]")["data-extension"]
    mark_the_page

    until_refreshed { Current.set(presence: "agent", actor_name: "claude-code") { Question.ask(text: "O forno 2 esquenta hoje?", prov: "observado", source: "SRC-0007") } }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 2).to_s, visible: :all }
    assert_equal selected, find("article[data-extension][data-selected]")["data-extension"]
    assert_same_page

    # Developer mode's switch lives on its own screen (P8-06): m opens the typed consent gate (P3-04), whose typed ok
    # stays as the owner has it through a refresh too.
    visit settings_developer_mode_path
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    press "m"
    within("dialog#gate-dialog[open]") { fill_in "Digite ok para confirmar", with: "o" }
    mark_the_page

    until_refreshed { Current.set(presence: "agent", actor_name: "claude-code") { Question.ask(text: "O forno 3 esquenta amanhã?", prov: "observado", source: "SRC-0007") } }

    within("aside") { assert_selector "a[href='/revisao'] .badge", text: (badge + 3).to_s, visible: :all }
    assert_selector "dialog#gate-dialog[open]"
    assert_equal "o", find_field("Digite ok para confirmar").value
    assert_same_page
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the list, both dialogs and the off page in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      turn_on_test_extension

      [ settings_extensions_path, new_settings_extension_deactivation_path("batches") ].each do |path|
        visit path
        assert_selector "h1", text: "Extensões"
        assert_no_axe_violations
      end

      turn_off_test_extension
      [ new_settings_extension_activation_path("batches"), "/fornadas/BATCH-0002" ].each do |path|
        visit path
        assert_selector "h1"
        assert_no_axe_violations
      end
    end
  end

  private
    # A reload would wipe this; a morph keeps it.
    def mark_the_page
      page.execute_script("window.livePage = 'the same page'")
    end

    def assert_same_page
      assert_equal "the same page", page.evaluate_script("window.livePage"), "the page was not reloaded"
    end

    # A chord holds its modifier down while the key goes: press(:control, :enter).
    def press(*keys)
      keyboard = page.driver.browser.action

      if keys.first.is_a?(Symbol) && keys.size > 1
        keyboard.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform
      else
        keyboard.send_keys(*keys).perform
      end
    end
end

# Extensões at a phone's width (E-21): the cards in one column, the switches still there, no keys.
class ExtensionsMobileTest < MobileSystemTestCase
  include TestExtension

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "lists the cards in one column and turns an extension on by touch" do
    visit settings_extensions_path

    within("article[data-extension=processes]") { click_on "Ligar Processos" }
    assert_selector "#toasts", text: "Processos ligada"
    assert_no_axe_violations
  end
end
