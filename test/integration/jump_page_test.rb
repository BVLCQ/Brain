require "test_helper"

# The jump menu's results (⌘K, E-04): the shell's dialog asks /ir-para as the owner types; the answer is the results
# frame, and on its own a page in the shell. Only the owner's session gets either.
class JumpPageTest < ActionDispatch::IntegrationTest
  setup do
    [ Task, Decision ].each { it.find_each(&:reindex) }
  end

  test "asks for the owner's session" do
    get jump_path(q: "forno")

    assert_response :unauthorized
    assert_select "#jump-results", count: 0
  end

  test "answers the dialog's frame with the ranked results and why each was found" do
    get dev_session_path
    get jump_path(q: "a-901"), headers: { "Turbo-Frame" => "jump_results" }

    assert_response :success
    assert_select "turbo-frame#jump_results[target=_top]" do
      assert_select "a[role=option][href=?]", "/tarefas/TASK-0901", count: 1 do
        assert_select ".badge", text: "tarefa"
        assert_select "*", text: "TASK-0901"
        assert_select "*", text: "Conferir o forno a lenha"
        assert_select "*", text: "código exato"
      end
    end
    assert_select "nav", count: 0
  end

  # Issue #112: what he looks for may be there, and the search not know it.
  test "says how many records the search misses when it finds none, and nothing of it when it finds" do
    Search.repair
    Search.index.remove(tasks(:forno))
    get dev_session_path

    get jump_path(q: "chaminé xyzzy"), headers: { "Turbo-Frame" => "jump_results" }
    assert_select "[data-search-doubt]", text: "1 registro salvo está fora da busca, e pode ser este. O conserto está em Configurações › Saúde."
    get jump_path(q: "natal"), headers: { "Turbo-Frame" => "jump_results" }
    assert_select "[data-search-doubt]", count: 0
  end

  test "says nothing was found, with the words typed escaped" do
    get dev_session_path
    get jump_path(q: "<b>xyzzy</b>"), headers: { "Turbo-Frame" => "jump_results" }

    assert_select "a[role=option]", count: 1
    assert_select "a[role=option][href='/perguntas/nova'][data-turbo-frame=ask_panel][data-ask-question='<b>xyzzy</b>']", text: /Perguntar ao Brain: “<b>xyzzy<\/b>”/
    assert_select "p", text: /Nada com “<b>xyzzy<\/b>”/
    assert_select "b", count: 0
  end

  test "shows the same list as a page in the shell" do
    get dev_session_path
    get jump_path

    assert_select "h1", count: 1, text: "Ir para"
    assert_select "main ul a[href]", count: Nav.entries.size + 1
    assert_select "main ul a[href='/perguntas/nova']", text: /Perguntar ao Brain…/
    assert_select "main [role=option]", count: 0
    assert_select "turbo-frame#jump_results", count: 1, message: "only the dialog's frame"
  end

  test "puts the jump menu and the cheat sheet in the shell, with the keys on their controls" do
    get dev_session_path
    get root_path

    assert_select "dialog#jump input[role=combobox][aria-controls=jump-results]", count: 1
    assert_select "dialog#cheatsheet h2", text: "Atalhos desta página"
    assert_select "aside button[aria-keyshortcuts=?]", "Meta+K Control+K", text: /Ir para…/
    assert_select "button[aria-keyshortcuts=?][aria-label=?]", "?", "Atalhos desta página"
    assert_select "button[aria-keyshortcuts=?][aria-label=?]", "`", "Atividade"
    Nav.entries.select(&:number).each do |entry|
      assert_select "nav a[href=?][aria-keyshortcuts=?]", entry.path, entry.number
    end
    assert_select "nav a[aria-keyshortcuts]", count: Nav.entries.count(&:number)
  end
end
