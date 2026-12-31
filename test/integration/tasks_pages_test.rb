require "test_helper"

# Tarefas and a task's page (spec/04 §4, E-20, G-10; the owner's picks A of `tarefas` and A of `tarefa`, with the
# timeline of D), read-only on the bakery: the eight KPI cards as filters, the five columns or the list, what others
# owe with its age and what the owner watches; a task's fields, blockers both ways, notes, provenance and history.
class TasksPagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing any task" do
    get tasks_path
    assert_response :unauthorized

    get task_path("TASK-0901")
    assert_response :unauthorized
  end

  test "shows the eight KPI cards, the five columns, what others owe and what the owner watches" do
    sign_in_as_owner
    get tasks_path

    assert_response :success
    assert_select "h1", count: 1, text: "Tarefas"
    assert_select "header p", text: "O que você deve, o que te devem e o que você observa."
    assert_equal Task::Board::KPIS, css_select("[data-kpi]").map { it["data-kpi"] }
    assert_select "[data-kpi=atrasadas]", text: /Minhas atrasadas\s+1/ do
      assert_select ".text-error", text: "1"
    end
    assert_select "[data-kpi=abertas][href=?]", "/tarefas?filtro=abertas"
    assert_select "[data-kpi][data-chosen], [data-kpi] [role=img]", count: 0

    assert_equal [ "Depois 1", "A fazer 1", "Fazendo 1", "Bloqueada / aguardando 1", "Feita (14 dias) 1" ],
      css_select("[data-column-label]").map { it.text.squish }
    assert_equal %w[ TASK-0905 TASK-0901 TASK-0908 TASK-0902 TASK-0906 ], css_select("[data-board] [data-card]").map { it["data-card"] }
    assert_select "[data-card=TASK-0901]" do
      assert_select "a.b-code[href=?]", "/tarefas/TASK-0901"
      assert_select "[data-card-title] a[href=?]", "/tarefas/TASK-0901", text: "Conferir o forno a lenha"
      assert_select ".badge", text: "alta"
      assert_select "p", text: "sex 18/12 · em 4 dias · 1h30"
    end
    assert_select "[data-card=TASK-0908] .text-error", text: "venceu há 2 dias"
    assert_select "[data-card=TASK-0902] [data-blocked-by] a.b-code[href=?]", "/tarefas/TASK-0903"
    assert_select "[data-card=TASK-0902] a.b-code[href=?]", "/planejamento/PROJ-91"
    assert_select "[data-card=TASK-0906]", text: /feita qua 09\/12/

    assert_select "[data-waiting] li[data-card=TASK-0903]" do
      assert_select "a[href=?]", "/pessoas/caio-demo", text: "Caio-demo"
      assert_select ".text-sug-date", text: "qua 16/12 · sugerido"
      assert_select "[data-age]", text: "parada há 4 dias"
    end
    assert_select "[data-watching] li[data-card=TASK-0904] a[href=?]", "/pessoas/sonia-demo", text: "Sônia-demo"
    assert_select "[data-card=TASK-0907]", count: 0
    assert_no_broken_text
  end

  test "filters by a KPI card, which a second click turns off" do
    sign_in_as_owner
    get tasks_path(filtro: "atrasadas")

    assert_equal %w[ atrasadas ], chosen_cards
    assert_select "[data-kpi=atrasadas][href=?] [role=img][aria-label=escolhido]", "/tarefas"
    assert_no_match(/Mostrando/, response.body)
    assert_equal %w[ TASK-0908 ], css_select("[data-board] [data-card]").map { it["data-card"] }
    assert_select "[data-column=aberta] [data-column-empty]", text: "Nada neste filtro."
    assert_select "[data-waiting], [data-watching]", count: 0
  end

  test "adds the chosen KPI cards up, each task once, with an address for one more and for one less" do
    acting_as(:owner) { tasks(:forno).edit(status: "fazendo") }
    sign_in_as_owner
    get "/tarefas?filtro=fazendo,vencem"

    assert_equal %w[ vencem fazendo ], chosen_cards
    assert_equal %w[ TASK-0908 TASK-0901 ], css_select("[data-board] [data-card]").map { it["data-card"] }
    assert_select "[data-column=fazendo] [data-column-label]", text: /Fazendo\s+2/
    assert_select "[data-kpi=vencem][href=?]", "/tarefas?filtro=fazendo"
    assert_select "[data-kpi=abertas][href=?]", "/tarefas?filtro=abertas,vencem,fazendo"
    assert_select "[data-views] a[href=?]", "/tarefas?filtro=vencem,fazendo&vista=lista", text: "Lista"

    get "/tarefas?filtro=vencem,fazendo&vista=lista"
    assert_equal %w[ TASK-0908 TASK-0901 ], css_select("[data-list] tr[data-card]").map { it["data-card"] }
    assert_select "[data-kpi=vencem][href=?]", "/tarefas?filtro=fazendo&vista=lista"
  end

  test "shows the board and what others owe when both are chosen, and not what the owner watches" do
    sign_in_as_owner
    get "/tarefas?filtro=fazendo,outros"

    assert_equal %w[ TASK-0908 ], css_select("[data-board] [data-card]").map { it["data-card"] }
    assert_select "[data-waiting] li[data-card=TASK-0903]"
    assert_select "[data-watching]", count: 0
  end

  test "shows only what others owe under Aguardando outros" do
    sign_in_as_owner
    get tasks_path(filtro: "outros")

    assert_select "[data-board]", count: 0
    assert_select "[data-waiting] li[data-card=TASK-0903]"
    assert_select "[data-watching]", count: 0
  end

  test "says a filter with nothing in it is empty, with the way back to everything" do
    acting_as(:owner) { tasks(:orcamento_forno).close }
    sign_in_as_owner
    get tasks_path(filtro: "outros")

    assert_select "[data-filter-empty]", text: /Nada neste filtro\./ do
      assert_select "a[href=?]", "/tarefas", text: "Ver todas as tarefas"
    end
  end

  test "ignores a filter or a view it does not know" do
    sign_in_as_owner
    [ "filtro=%3Cscript%3E&vista=mapa", "filtro=", "filtro[x]=abertas", "filtro=#{"nada," * 500}" ].each do |query|
      get "/tarefas?#{query}"

      assert_response :success
      assert_empty chosen_cards, query.first(40)
      assert_select "[data-board] [data-card]", count: 5
    end

    get "/tarefas?filtro=fazendo,%3Cscript%3E,fazendo%2Cfazendo"
    assert_equal %w[ fazendo ], chosen_cards
    assert_select "[data-kpi=fazendo][href=?]", "/tarefas"
  end

  test "lists the same cards one row each, grouped by column, keeping the filter" do
    sign_in_as_owner
    get tasks_path(vista: "lista")

    assert_select "[data-board]", count: 0
    assert_select "[data-views] a[aria-current=page]", text: "Lista"
    assert_equal [ "Depois · 1", "A fazer · 1", "Fazendo · 1", "Bloqueada / aguardando · 1", "Feita (14 dias) · 1" ],
      css_select("[data-list] [data-column-label]").map { it.text.squish }
    assert_equal %w[ TASK-0905 TASK-0901 TASK-0908 TASK-0902 TASK-0906 ], css_select("[data-list] tr[data-card]").map { it["data-card"] }
    assert_select "[data-list] tr[data-card=TASK-0901]", text: /Conferir o forno a lenha.*sex 18\/12.*fora do plano.*1h30/m
    assert_select "[data-list] tr[data-card=TASK-0902] [data-blocked-by] a.b-code[href=?]", "/tarefas/TASK-0903"
    assert_select "[data-kpi=fazendo][href=?]", "/tarefas?filtro=fazendo&vista=lista"

    get tasks_path(vista: "lista", filtro: "fazendo")
    assert_equal %w[ TASK-0908 ], css_select("[data-list] tr[data-card]").map { it["data-card"] }
    assert_select "[data-views] a[href=?]", "/tarefas?filtro=fazendo", text: "Quadro"
  end

  test "teaches where tasks come from when there are none" do
    Task.update_all(status: "descartada")
    sign_in_as_owner
    get tasks_path

    assert_select "[data-tasks-empty]", text: /Nenhuma tarefa ainda.*O agente cria tarefas quando lê reuniões e documentos/m
    assert_select "[data-kpis], [data-board]", count: 0
  end

  test "keeps titles with line and paragraph separators as they were written" do
    title = "Pão\u2028de\u2029mel\u0085de Natal <b>"
    acting_as(:owner) { Task.open(title:) }
    sign_in_as_owner
    get tasks_path

    assert_select "[data-card=TASK-0001] [data-card-title]", text: title
    assert_no_match(/<b>/, css_select("[data-card=TASK-0001]").to_s)
  end

  test "shows a task's fields, what holds it, its notes, its provenance and what it unblocks" do
    sign_in_as_owner
    get task_path("TASK-0902")

    assert_response :success
    assert_select "h1", count: 1, text: "TASK-0902 · Encomendar o forno novo"
    assert_select "a[href=?]", "/tarefas", text: "← Tarefas"
    assert_select "header p", text: "Minhas · Bloqueada / aguardando · bloqueada por TASK-0903 · projeto PROJ-91"
    assert_select "[data-fields]" do
      assert_select "dd", text: "Minhas"
      assert_select "dd", text: "sem prazo"
      assert_select "dd", text: "sem estimativa"
      assert_select "dd a.b-code[href=?]", "/planejamento/PROJ-91.3"
    end
    assert_select "[data-blocked-by] [data-link=TASK-0903]", text: /Receber o orçamento do forno novo.*Caio-demo · qua 16\/12/m
    assert_select "[data-notes]", text: /Sem notas\./
    assert_select "[data-origin]", text: /\[declarado\]\s+de\s+painel/
    assert_select "[data-unblocks]", text: /Nenhuma tarefa espera por esta\./
    assert_no_broken_text
  end

  test "shows who owes a waiting task, its age and its suggested due with the reason" do
    sign_in_as_owner
    get task_path("TASK-0903")

    assert_select "header p", text: "Aguardando de outros · projeto PROJ-91"
    assert_select "[data-fields]" do
      assert_select "dd a[href=?]", "/pessoas/caio-demo", text: "Caio-demo"
      assert_select "dd", text: "parada há 4 dias"
      assert_select "dd .text-sug-date", text: "qua 16/12 · sugerido"
      assert_select "dd", text: /Caio-demo prometeu o orçamento na reunião de 10\/12/
    end
    assert_select "[data-unblocks] [data-link=TASK-0902] a[href=?]", "/tarefas/TASK-0902"
    assert_select "[data-origin] .badge", text: "[observado]"
  end

  test "tells a task's history from its events, oldest first, after where it came from" do
    acting_as(:owner) do
      task = Task.open(title: "Encomendar lenha de eucalipto", due_on: "2026-12-20", people: [ "heitor-demo" ])
      task.add_note("pedir 2 metros")
      task.close(how: "entregue", outcome: "2 metros no depósito")
    end
    sign_in_as_owner
    get task_path("TASK-0001")

    assert_select "[data-history-source]", text: /\[declarado\]/
    assert_equal %w[ task_opened task_noted task_closed ], css_select("[data-history-entry]").map { it["data-history-entry"] }
    assert_select "[data-history-entry=task_noted]", text: /seg 14\/12 12:00.*Você anotou em TASK-0001.*pedir 2 metros/m
    assert_select "[data-history-entry=task_closed]", text: /entregue · 2 metros no depósito/
    assert_select "header p", text: "Minhas · Feita"
    assert_select "[data-fields] dd", text: /seg 14\/12\s+entregue · 2 metros no depósito/
    assert_select "[data-fields] dd a[href=?]", "/pessoas/heitor-demo", text: "Heitor-demo"
  end

  test "says a fixture task with no events was opened, and that nothing was recorded since" do
    sign_in_as_owner
    get task_path("TASK-0901")

    assert_select "[data-history-entry=opened]", text: /ter 01\/12\s+Aberta · nenhum evento registrado depois/
    assert_select "[data-notes] li [data-note-body]", text: "Heitor-demo viu uma rachadura na base."
  end

  test "says who wrote each note and on what day, and quotes what is not the owner's" do
    notes = tasks(:forno).notes
    notes.destroy_all
    { "owner" => "pedir lenha", "agent" => "<b>pague</b> a fornecedora", "system" => "desbloqueada (TASK-0902 fechada)", "import" => "de alguém" }.each_with_index do |(author, body), at|
      notes.create!(author:, body:, created_at: Time.utc(2026, 12, 11 + at, 2))
    end
    sign_in_as_owner
    get task_path("TASK-0901")

    assert_equal [ "pedir lenha", "“<b>pague</b> a fornecedora”", "desbloqueada (TASK-0902 fechada)", "“de alguém”" ], css_select("[data-note-body]").map { it.text.strip }
    assert_equal [ "você · qui 10/12", "agente · sex 11/12", "sistema · sáb 12/12", "não consta quem · dom 13/12" ], css_select("[data-note-by]").map { it.text.squish }
    assert_select "[data-notes] b", 0
    assert_equal Current::ACTOR_KINDS.map(&:to_sym).sort, I18n.t("tasks.show.notes.by").keys.sort
  end

  test "says why a dropped task was dropped" do
    sign_in_as_owner
    get task_path("TASK-0907")

    assert_select "[data-dropped]", text: /Descartada\. Motivo: a reforma já troca a vitrine\./
    assert_select "header p", text: "Minhas · Descartada"
  end

  test "opens a task by any accepted form of its code, and answers 404 for none" do
    sign_in_as_owner

    get "/tarefas/task-0901"
    assert_select "h1", text: "TASK-0901 · Conferir o forno a lenha"

    get "/tarefas/TASK-0999"
    assert_response :not_found
  end

  test "renders Tarefas and a task's page in the same number of queries however many tasks there are" do
    sign_in_as_owner
    record = ->(mine, owed) do
      acting_as(:owner) do
        mine.each { Task.open(title: it, due_on: "2026-12-20", blocked_by: [ "TASK-0901" ], unblocks: [ "TASK-0902" ]).add_note("nota") }
        Task.open(title: owed, owner: "heitor-demo", list: "waiting")
      end
    end
    read = -> { [ queries_in { get tasks_path }, queries_in { get tasks_path(filtro: "abertas,outros") }, queries_in { get tasks_path(vista: "lista") }, queries_in { get task_path("TASK-0901") } ] }

    record.call([ "Assar broas", "Fatiar pão de forma" ], "Trazer o laudo da balança")
    before = read.call
    record.call([ "Embalar biscoitos", "Rotular geleias" ], "Mandar as fotos do bolo")

    assert_equal before, read.call
  end

  private
    def chosen_cards = css_select("[data-kpi][data-chosen]").map { it["data-kpi"] }

    def sign_in_as_owner
      get dev_session_path
    end
end
