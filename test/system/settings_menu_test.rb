require "application_system_test_case"

# Configurações' menu in the place of the main one, with "<" back to the page he left (P-28, P2-17), in a real browser: exactly that page,
# whatever he did in between, in each tab its own; Esc for it, after whatever is nearer; and the keys and the scroll of who walks the sections.
class SettingsMenuSystemTest < ApplicationSystemTestCase
  include TestExtension

  LEFT = "/tarefas?filtro=atrasadas&vista=lista".freeze

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "< and Esc give back the page he left, with its filters, however many sections he walked" do
    [ -> { back.click }, -> { press :escape } ].each do |leave|
      visit LEFT
      open_settings
      assert_no_selector "aside nav[aria-label='Áreas']"
      %w[ Saúde Extensões Memória ].each { walk_to it }
      assert_back_to "Tarefas", LEFT

      leave.call
      assert_current_path LEFT
      assert_selector "h1", text: "Tarefas"
      assert_selector "aside nav[aria-label='Áreas'] a[aria-current=page]", text: "Tarefas"
    end
  end

  test "goes to Início from a direct link, and each tab goes back to its own page" do
    visit LEFT
    open_settings
    other = open_new_window
    within_window other do
      visit settings_health_path
      assert_back_to "Início", "/"
      walk_to "Perfil"
      assert_back_to "Início", "/"

      visit "/pessoas"
      open_settings
      assert_back_to "Pessoas", "/pessoas"
      back.click
      assert_current_path "/pessoas"
    end

    walk_to "Perfil"
    assert_back_to "Tarefas", LEFT
  ensure
    other&.close
  end

  test "knows the page he left after Voltar and Avançar, a page drawn from Turbo's copy, a full load and a live refresh" do
    visit LEFT
    open_settings
    walk_to "Saúde"
    2.times { page.go_back }
    assert_current_path LEFT
    assert_selector "h1", text: "Tarefas"
    click_area "Pessoas"
    assert_selector "h1", text: "Pessoas"
    open_settings
    assert_back_to "Pessoas", "/pessoas"

    back.click
    assert_selector "h1", text: "Pessoas"
    click_area "Decisões"
    assert_selector "h1", text: "Decisões"
    page.go_back
    assert_selector "h1", text: "Pessoas"
    assert_page_settled
    page.go_back
    assert_selector "h1", text: "Configurações"
    assert_page_settled
    assert_back_to "Pessoas", "/pessoas"

    page.refresh
    assert_back_to "Pessoas", "/pessoas"
    until_refreshed { Event.broadcast_refresh }
    assert_back_to "Pessoas", "/pessoas"
    press :escape
    assert_current_path "/pessoas"
  end

  # What opens in its own place moves the address with no visit (in_place_controller, `moveTo`).
  test "goes back to the address the page had when he left, not the one it opened with" do
    visit "/tarefas"
    assert_page_settled
    page.execute_script(<<~JS)
      const address = new URL("/tarefas?vista=lista", location.origin)
      Turbo.session.history.push(address)
      Turbo.session.view.lastRenderedLocation = address
    JS
    open_settings
    assert_back_to "Tarefas", "/tarefas?vista=lista"
  end

  test "goes to Início when what the tab kept is not an address of Brain" do
    [ '{"address":"https://padaria-demo.example/tarefas","name":"Tarefas"}', '{"address":"//padaria-demo.example","name":"Tarefas"}',
      '{"address":"/.//padaria-demo.example/tarefas","name":"Tarefas"}', '{"address":"javascript:alert(1)","name":"Tarefas"}',
      '{"name":"Tarefas"}', '{"address":"/tarefas"}', '{"address":"/tarefas","name":""}', "null", "{" ].each do |kept|
      visit settings_path
      page.execute_script("sessionStorage.setItem('brain-before-settings', arguments[0])", kept)
      visit settings_health_path
      assert_selector "h1", text: "Saúde"
      assert_back_to "Início", "/"
    end
  end

  test "Esc takes what is nearer first: a dialog, the activity, a box opened on the page" do
    visit LEFT
    open_settings
    walk_to "Memória"
    press "?"
    assert_selector "dialog#cheatsheet[open] li[data-keyshortcuts=Escape]", text: "Voltar para Tarefas"
    assert_selector "dialog#cheatsheet li[data-keyshortcuts=Escape] kbd", text: "Esc", exact_text: true
    press :escape
    assert_no_selector "dialog[open]"
    assert_current_path settings_memory_path

    press "`"
    assert_checked_field "activity-toggle", visible: :all
    press :escape
    assert_unchecked_field "activity-toggle", visible: :all
    assert_current_path settings_memory_path

    box = find("details.dropdown summary", match: :first)
    box.click
    assert_selector "details.dropdown[open]"
    press :escape
    assert_no_selector "details.dropdown[open]"
    assert_current_path settings_memory_path

    press :escape
    assert_current_path LEFT
  end

  test "Esc clears the search of Limites dos agentes from anywhere on the page, and goes back once it is empty" do
    visit LEFT
    open_settings
    walk_to "Limites dos agentes"
    fill_in "limits-search", with: "reabrir"
    press :escape
    assert_field "limits-search", with: ""
    assert_current_path settings_agent_limits_path

    fill_in "limits-search", with: "reabrir"
    find("main h1").click
    press :escape
    assert_field "limits-search", with: ""
    assert_current_path settings_agent_limits_path

    find("#limits-search").click
    press :escape
    assert_current_path LEFT
  end

  test "Esc leaves nothing behind that would be lost: a token shown once stays until he closes it, and < by the mouse still leaves" do
    visit LEFT
    open_settings
    walk_to "Agentes"
    within("#access_token_form") { fill_in "access_token[name]", with: "Agente do balcão" }
    click_button "Criar token"
    token = find("[data-issued-token] input").value

    2.times { press :escape }
    assert_selector "#toasts [data-held-back]", text: "ainda não foi salvo", count: 1
    assert_equal token, find("[data-issued-token] input").value
    assert_current_path settings_agents_path

    back.click
    assert_current_path LEFT
    assert_no_selector "[data-held-back]"

    open_settings
    walk_to "Agentes"
    within("#access_token_form") { fill_in "access_token[name]", with: "Agente do forno" }
    click_button "Criar token"
    find("[data-issued-token] [data-action='issued-token#close']").click
    assert_no_selector "[data-issued-token]"
    press :escape
    assert_current_path LEFT
  end

  test "Esc stays while a text, a box, a list or a choice of the page is not as the page brought it, and goes back once it is" do
    visit LEFT
    open_settings

    walk_to "Repositórios"
    path = find("[data-repository-form] input[type=text]")
    path.fill_in with: "~/receitas-demo"
    press :escape
    assert_no_selector "[data-held-back]"
    find("main h1").click
    assert_held { assert_equal "~/receitas-demo", path.value }
    path.fill_in with: ""
    find("main h1").click
    press :escape
    assert_current_path LEFT

    open_settings
    walk_to "Agentes"
    find("#access_token_write").click
    assert_held { assert_checked_field "access_token_write" }
    find("#access_token_write").click
    press :escape
    assert_current_path LEFT

    open_settings
    walk_to "Atalhos"
    select "sem tecla", from: "number-key-pessoas"
    find("main h1").click
    assert_held { assert_select "number-key-pessoas", selected: "sem tecla" }
    find("[data-number-key=pessoas] [data-command=number-key-save]").click
    assert_selector "[data-number-key=pessoas] [data-command=number-key-reset]"
    assert_page_settled
    press :escape
    assert_current_path LEFT
  end

  # No page of the Core's has a choice of radios today; an extension's section may.
  test "Esc stays with a choice of radios he changed, in what an extension's section draws" do
    visit LEFT
    open_settings
    page.execute_script(<<~JS)
      document.querySelector("main").insertAdjacentHTML("beforeend",
        "<label><input type='radio' name='forno' value='lenha' checked>Lenha</label><label><input type='radio' name='forno' value='gas'>Gás</label>")
    JS
    choose "Gás"
    assert_held { assert_checked_field "Gás" }
    choose "Lenha"
    press :escape
    assert_current_path LEFT
  end

  test "Esc stays with what he typed and Brain refused, and a search is nothing to save" do
    visit LEFT
    open_settings
    visit settings_doors_path(porta: "exports")
    find_field("exports[export_folder]").fill_in with: "/nada-demo"
    find("[data-command=export-folder]").click
    assert_selector "#exports-folder-refused"
    find("main h1").click
    assert_held { assert_field "exports[export_folder]", with: "/nada-demo" }

    visit settings_extension_store_path
    find("#store-search").fill_in with: "fornadas"
    find("main h1").click
    press :escape
    assert_current_path LEFT
  end

  test "the numbers of the areas do nothing until he goes back, and Ir para… still leads to them" do
    open_settings
    %w[ 1 2 3 7 ].each { press it }
    assert_page_settled
    assert_current_path settings_path

    click_button "Ir para…"
    within("dialog#jump") { click_on "Tarefas" }
    assert_selector "h1", text: "Tarefas"
    press "7"
    assert_selector "h1", text: "Pessoas"
  end

  test "keeps the keys in the menu, on the section he is in, from the sidebar's Configurações on" do
    enter_on "#shell-sidebar a[href='/configuracoes']"
    assert_selector "#settings-menu a[aria-current=page]:focus", text: "Visão geral"

    Nav::SETTINGS.drop(1).each do |setting|
      press :tab
      press :enter
      assert_selector "h1"
      assert_selector "#settings-menu a[aria-current=page]:focus", text: I18n.t(setting.label), exact_text: true
      assert_current_path setting.path
    end
  end

  test "keeps the menu where he had it, with the section in sight, and starts from its top when he comes in again" do
    current_window.resize_to(1200, 480)
    visit settings_path
    assert_equal 0, menu_scroll
    page.execute_script("document.querySelector('.drawer-side').scrollTop = 150")
    walk_to "Fontes"
    assert_page_settled
    assert_in_delta 150, menu_scroll, 1

    visit settings_extensions_path
    assert_page_settled
    assert_operator menu_scroll, :>, 0
    assert evaluate_script("(() => { const { top, bottom } = document.querySelector('#settings-menu [aria-current=page]').getBoundingClientRect(); return top >= 0 && bottom <= innerHeight })()"), "Extensões is in sight"
    assert_equal 0, evaluate_script("scrollY")

    press :escape
    assert_selector "h1", text: "Início"
    open_settings
    assert_page_settled
    assert_equal 0, menu_scroll
  ensure
    current_window.resize_to(*DESKTOP)
  end

  test "keeps < and its title in sight in a low window, over none of the sections the keys reach" do
    current_window.resize_to(1200, 480)
    visit settings_path
    walk_to "Extensões"
    assert_page_settled
    assert_operator menu_scroll, :>, 0
    assert in_sight?("#settings-menu [data-settings-menu-target=back]"), "< is in sight"
    assert in_sight?("#settings-menu h2"), "the title is in sight"

    execute_script("document.querySelector('#settings-menu a[aria-current=page]').focus()")
    (Nav::SETTINGS.size - 1).times do
      page.driver.browser.action.key_down(:shift).send_keys(:tab).key_up(:shift).perform
      assert in_sight?("#settings-menu a:focus"), "the section with the focus is under nothing"
    end
    back.click
    assert_selector "h1", text: "Início"
  ensure
    current_window.resize_to(*DESKTOP)
  end

  test "an extension turned off in another tab, with its section open here, leaves the menu and the way back" do
    turn_on_test_extension
    visit LEFT
    open_settings
    walk_to "Fornadas"
    assert_selector "[data-settings-panel=batches]"

    turn_off_test_extension
    assert_selector "[data-settings-panel-off=batches]"
    assert_no_selector "#settings-menu a", text: "Fornadas"
    assert_back_to "Tarefas", LEFT
    click_link "Abrir Extensões"
    assert_selector "h1", text: "Extensões"
    assert_back_to "Tarefas", LEFT
  end

  test "goes back to the step of the setup that sent him to Configurações" do
    visit "/configuracao/voce"
    assert_page_settled
    title = find("h1").text
    page.execute_script("Turbo.visit('/configuracoes/agentes')")
    assert_selector "h1", text: "Agentes"
    assert_back_to title, "/configuracao/voce"
    press :escape
    assert_current_path "/configuracao/voce"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core with the menu beside a section, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      visit LEFT
      open_settings
      assert_no_axe_violations
      walk_to "Limites dos agentes"
      assert_no_axe_violations
    end
  end

  private
    def press(key) = page.driver.browser.action.send_keys(key).perform

    def back = find("#settings-menu [data-settings-menu-target=back]")

    def open_settings
      click_area "Configurações"
      assert_selector "h1", text: "Configurações"
    end

    def click_area(name) = within("aside nav[aria-label='Áreas']") { click_link name }

    def walk_to(name)
      within("#settings-menu") { click_link name, exact: true }
      assert_selector "#settings-menu a[aria-current=page]", text: name, exact_text: true
    end

    def assert_back_to(name, path)
      assert_selector "#settings-menu a[href='#{path}'][aria-label='Voltar para #{name}'][title='Voltar para #{name}']"
    end

    def enter_on(selector)
      find(selector)
      execute_script("document.querySelector(arguments[0]).focus()", selector)
      press :enter
    end

    # Esc pressed, and the page is still here with what it held, said once.
    def assert_held
      at = current_path
      press :escape
      assert_selector "#toasts [data-held-back]", count: 1
      assert_current_path at, ignore_query: true
      yield
    end

    # Drawn in the window, with nothing over its middle.
    def in_sight?(selector)
      evaluate_script(<<~JS, selector)
        ((element) => {
          const { x, y, width, height } = element.getBoundingClientRect()
          return element.contains(document.elementFromPoint(x + width / 2, y + 2)) && element.contains(document.elementFromPoint(x + width / 2, y + height - 2))
        })(document.querySelector(arguments[0]))
      JS
    end

    def menu_scroll = evaluate_script("document.querySelector('.drawer-side').scrollTop")
end

# On a phone (E-21): the drawer has the sections with "<" at its top, and the page has no menu of its own.
class SettingsMenuMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "the drawer reaches every section and gives back the page he left" do
    visit "/tarefas?filtro=atrasadas"
    open_menu
    click_link "Configurações"
    assert_selector "h1", text: "Configurações"

    Nav::SETTINGS.drop(1).each do |setting|
      open_menu
      within("#settings-menu") { click_link I18n.t(setting.label), exact: true }
      assert_current_path setting.path
      assert_no_selector "aside nav", visible: true
      assert_selector "main h1", count: 1
    end

    open_menu
    back, first = find("#settings-menu a[aria-label='Voltar para Tarefas']"), find("#settings-menu nav a", match: :first)
    assert_operator back.rect.y, :<, first.rect.y
    assert_operator back.rect.y, :>=, 0
    assert_no_axe_violations
    back.click
    assert_current_path "/tarefas?filtro=atrasadas"
    assert_no_selector "aside nav", visible: true
  end

  test "Tab and Enter alone open the drawer, walk to a section and go back" do
    visit "/pessoas"
    open_menu
    click_link "Configurações"
    assert_selector "h1", text: "Configurações"

    focus "[data-shell-menu-target=opener]"
    press :enter
    assert_selector "aside button[aria-label='Fechar o menu']:focus"
    press :tab
    assert_selector "#settings-menu a[aria-label='Voltar para Pessoas']:focus"
    press :tab
    assert_selector "#settings-menu a:focus", text: "Visão geral"
    press :tab
    press :enter
    assert_selector "h1", text: "Saúde"

    focus "[data-shell-menu-target=opener]"
    press :enter
    assert_selector "aside button[aria-label='Fechar o menu']:focus"
    press :tab
    press :enter
    assert_current_path "/pessoas"
  end

  private
    def open_menu = click_button("Abrir o menu")
    def focus(selector) = execute_script("document.querySelector(arguments[0]).focus()", selector)
    def press(key) = page.driver.browser.action.send_keys(key).perform
end
