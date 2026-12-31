require "test_helper"

# Configurações' menu in the place of the main one (P-28, P2-17), as the server draws it: the sections alone in the sidebar, "<" to Início
# until his browser says where he was, and which pages may be gone back to. What the browser does with it is SettingsMenuSystemTest's.
class SettingsMenuTest < ActionDispatch::IntegrationTest
  include TestExtension

  setup { get dev_session_path }

  test "has the sections and Ir para… in the sidebar, with the brand and the foot, and none of the areas, their numbers or Revisão's count" do
    get settings_health_path

    assert_select "aside#shell-sidebar" do
      assert_select "h2", text: "Configurações", count: 1
      assert_select "nav[aria-label=?]", "Seções de Configurações", count: 1
      assert_select "nav[aria-label=?]", "Áreas", count: 0
      assert_select "[data-nav-number], .badge", count: 0
      assert_select "a[href='/tarefas'], a[href='/revisao']", count: 0
      assert_select "button[aria-keyshortcuts='Meta+K Control+K']", text: /Ir para…/, count: 1
      assert_select "span", text: "Brain"
      assert_select "[data-status=agent]", count: 1
      assert_select "a[href=?]", Nav::NEWS_PATH, text: /Novidades/
    end
    assert_equal [ "Escape", "Meta+K Control+K" ], css_select("#shell-sidebar [aria-keyshortcuts]").map { it["aria-keyshortcuts"] }
    assert_select "main nav, main .tabs", count: 0
  end

  test "sends < to Início, by its name and by Esc, until the browser knows more" do
    get settings_path

    assert_select "#settings-menu a[href='/'][aria-label='Voltar para Início'][aria-keyshortcuts=Escape][data-action*='keydown.esc@document->hotkey#click']", count: 1
    assert_select "#settings-menu[data-settings-menu-back-value='Voltar para {page}']"
  end

  test "marks the pages < may lead to: Brain's own outside Configurações, drawn by a GET" do
    [ "/", "/tarefas?filtro=atrasadas", "/planejamento/GOAL-91", "/configuracao/voce", activity_path ].each do |path|
      get path
      assert_select "meta[name=brain-way-back]", { count: 1 }, path
    end
    (Nav::SETTINGS.map(&:path) + [ Nav::NEWS_PATH, "/configuracoes/extensoes/loja" ]).each do |path|
      get path
      assert_response :success, path
      assert_select "meta[name=brain-way-back]", { count: 0 }, path
    end

    post "/tarefas", params: { task: { title: "" } }
    assert_response :unprocessable_entity
    assert_select "meta[name=brain-way-back]", count: 0

    reset!
    get "/tarefas"
    assert_response :unauthorized
    assert_select "meta[name=brain-way-back]", count: 0
  end

  test "keeps the menu, with the section marked, around a form that was refused" do
    # One the model refuses, and one the command's params refuse, before any callback of the page.
    [ { name: "" }, { name: "Logística", aliases: Array.new(51) { "a#{it}" } } ].each do |area|
      post "/configuracoes/perfil/areas", params: { area: }

      assert_response :unprocessable_entity
      assert_select "dialog#form-dialog"
      assert_select "#settings-menu a[aria-current=page]", text: "Perfil", count: 1
    end
  end

  test "keeps the way back to the setup in the foot until Brain knows its owner" do
    Person.where(owner: true).update_all(owner: false)
    get settings_agents_path

    assert_select "#settings-menu a[aria-current=page]", text: "Agentes"
    assert_select "#shell-sidebar a[data-setup][href='/configuracao'][aria-keyshortcuts=q]", text: "Continuar a configuração"
  end

  test "has an extension's section while it is on, and says that it is off, with the menu beside it, once it is not" do
    turn_on_test_extension
    get "/configuracoes/fornadas"
    assert_select "#settings-menu a[aria-current=page][href='/configuracoes/fornadas']", count: 1
    assert_select "#shell-sidebar a[href='/fornadas']", count: 0

    turn_off_test_extension
    get "/configuracoes/fornadas"
    assert_response :not_found
    assert_select "h1", count: 1, text: /desligada/
    assert_select "[data-settings-panel-off=batches] a[href=?]", settings_extensions_path, text: "Abrir Extensões"
    assert_select "#settings-menu a[href='/configuracoes/fornadas'], #settings-menu a[aria-current]", count: 0
    assert_select "#settings-menu nav a", count: Nav::SETTINGS.size

    # Asked for in another format it is the same page that is missing, and no error of Brain's.
    get "/configuracoes/fornadas.json"
    assert_response :not_found

    get "/configuracoes/nada-disso"
    assert_response :not_found
    assert_select "[data-settings-panel-off]", count: 0
  end
end
