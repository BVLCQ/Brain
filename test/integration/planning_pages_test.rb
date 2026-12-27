require "test_helper"

# Planejamento and a goal's page (spec/04 §4, K-01, E-08, L-05; the owner's picks F of `planejamento` and B of `goal`),
# read-only on the bakery: the four columns, a branch chosen by a goal, a project's or a deliverable's code, each
# deliverable with its tasks and only its own files, Fora do plano, and the goal's tabs.
class PlanningPagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing the plan" do
    get planning_path

    assert_response :unauthorized
    assert_select "[data-branch], [data-outside-plan]", count: 0
  end

  test "opens the first goal's first project on the first deliverable with open work" do
    sign_in_as_owner
    get planning_path

    assert_response :success
    assert_select "h1", count: 1, text: "Planejamento"
    assert_select "header p", text: "3 objetivos · 4 projetos · 8 entregáveis. 1 entregável atrasado. " \
      "O progresso é calculado dos pesos; mudar a estrutura passa pelo portão."
    assert_equal [ "Objetivos", "Projetos", "Entregáveis de PROJ-91", "Forno misto instalado · PROJ-91.3", "Fora do plano", "Histórico do plano" ],
      css_select("main h2").map { it.text.squish }
    assert_select "[data-column=goals] li[data-goal]", count: 3
    assert_select "[data-column=goals] a[aria-current=true]", text: /Primeiro ponto sem sustos/
    assert_select "[data-column=projects] a[aria-current=true][href=?]", "/planejamento/PROJ-91"
    assert_select "[data-column=deliverables] a[aria-current=true][href=?]", "/planejamento/PROJ-91.3"
    assert_no_broken_text
  end

  test "shows each goal's computed progress with the declared value beside it, and its health" do
    sign_in_as_owner
    get planning_path

    assert_select "li[data-goal=GOAL-91]" do
      assert_select ".radial-progress[aria-valuenow='31']", text: "31%"
      assert_select "span", text: "em risco · declarado 35%"
      assert_select "[data-health-reason]", text: "PROJ-92.2 venceu há 1d (Cardápio e precificação)"
    end
    assert_select "li[data-goal=GOAL-92] span", text: "travado · não declarado"
    assert_select "li[data-goal=GOAL-93] .radial-progress", text: "—"
  end

  test "lists the chosen goal's projects with their owner and open tasks" do
    sign_in_as_owner
    get planning_path

    assert_select "li[data-project=PROJ-91]", text: /PROJ-91 · 25% · Você \(demo\) · 2 tarefas abertas/
    assert_select "li[data-project=PROJ-92]", text: /PROJ-92 · 40% · Marina-demo · 1 tarefa aberta/
  end

  test "lists the chosen project's deliverables with their state, due date and tasks, and the tasks on none" do
    sign_in_as_owner
    get planning_path

    assert_select "[data-column=deliverables]" do
      assert_select "li[data-deliverable]", count: 4
      assert_select "li[data-deliverable='PROJ-91.1'] [data-state=feito][aria-label=feito]"
      assert_select "li[data-deliverable='PROJ-91.2'] .line-through", text: "Alvenaria da fachada"
      assert_select "li[data-deliverable='PROJ-91.3']", text: /0\/1 tarefa feita\s+1 bloqueada/
      assert_select "li[data-deliverable='PROJ-91.4']", text: /sem tarefas/
      assert_select "[data-loose-tasks]", text: /Do projeto, sem entregável · 1/ do
        assert_select "li[data-task=TASK-0903]", text: /Caio-demo me deve\s+qua 16\/12 · sugerido/
        assert_select "li[data-task=TASK-0903] .text-sug-date"
      end
    end
  end

  test "shows the chosen deliverable titled by its name and code, with its tasks" do
    sign_in_as_owner
    get planning_path

    assert_select "[data-column=tasks]" do
      assert_select "[data-chosen-deliverable='PROJ-91.3']", text: /sex 18\/12\s+· peso 4 · PROJ-91 Reforma da loja › GOAL-91/
      assert_select "li[data-task=TASK-0902]" do
        assert_select "a[href=?]", "/tarefas/TASK-0902", text: "Encomendar o forno novo"
        assert_select ".badge-warning", text: "Bloqueada"
        assert_select "span", text: "sem prazo"
      end
    end
  end

  test "opens the branch a deliverable's code names, with only that deliverable's own files (L-05)" do
    sign_in_as_owner
    get "/planejamento/PROJ-91.1"

    assert_response :success
    assert_select "[data-column=tasks] h2", text: "Planta da reforma aprovada · PROJ-91.1"
    assert_select "[data-files] summary", text: "1 arquivo deste entregável"
    assert_select "[data-files] li[data-file]", count: 1
    assert_select "[data-files] li[data-file=SRC-0902]" do
      assert_select "a[href=?]", "/documentos/SRC-0902?aba=original", text: "Original"
      assert_select "a[href=?]", "/documentos/SRC-0902?aba=resumo", text: "Resumo"
    end
    assert_select "[data-file=SRC-0901]", count: 0
  end

  test "opens a project's branch by its code in any form, and a goal's by the query" do
    sign_in_as_owner

    get "/planejamento/P92"
    assert_select "[data-column=deliverables] h2", text: "Entregáveis de PROJ-92"
    assert_select "li[data-deliverable='PROJ-92.2']", text: /venceu há 1 dia/
    assert_select "li[data-deliverable='PROJ-92.2'] .text-error"
    assert_select "[data-loose-tasks] li[data-task=TASK-0908]", text: /Fazendo\s+venceu há 2 dias/

    get planning_path(objetivo: "G92")
    assert_select "[data-column=goals] a[aria-current=true]", text: /Parceria com produtores locais/
    assert_select "[data-column=tasks] h2", text: "Contratos com três produtores · PROJ-93.1"
  end

  test "answers not found for a project or deliverable Brain does not hold" do
    sign_in_as_owner

    [ "/planejamento/PROJ-999", "/planejamento/PROJ-91.9" ].each do |path|
      get path
      assert_response :not_found, path
    end
  end

  test "lists the owner's open tasks in no project as Fora do plano (E-08)" do
    sign_in_as_owner
    get planning_path

    assert_select "[data-outside-plan] li[data-task]", count: 2
    assert_select "[data-outside-plan] li[data-task=TASK-0901]", text: /Conferir o forno a lenha\s+aberta/
    assert_select "[data-outside-plan] li[data-task=TASK-0905]", text: /depois/
  end

  test "says when there is no goal yet, and when nothing sits outside the plan" do
    ActiveRecord::Base.connection.disable_referential_integrity { [ Task, Artifact, ProgressDeclaration, Deliverable, Project, Goal ].each(&:delete_all) }
    sign_in_as_owner
    get planning_path

    assert_select "[data-planning-empty] h2", text: "Nenhum objetivo ainda"
    assert_select "[data-branch]", count: 0
    assert_select "[data-outside-plan] p.text-success", text: "Todo o trabalho aberto está ligado a um projeto."
  end

  test "escapes the titles the plan holds" do
    acting_as(:owner) { Task.open(title: "<script>alert(\"plano\")</script>", deliverable: "PROJ-91.3") }
    sign_in_as_owner
    get "/planejamento/PROJ-91.3"

    assert_includes response.body, "&lt;script&gt;alert(&quot;plano&quot;)&lt;/script&gt;"
    assert_not_includes response.body, "<script>alert("
  end

  test "renders the same page for any number of tasks and deliverables" do
    sign_in_as_owner
    before = queries_in { get planning_path }
    goal_before = queries_in { get goal_path("GOAL-91", aba: "projetos") }

    acting_as(:owner) do
      projects(:reforma).add_deliverable(title: "Bancada fria instalada", due: "2027-01-20")
      [ "Assar broas", "Fatiar pão de forma" ].each { Task.open(title: it, deliverable: "PROJ-91.3") }
      Task.open(title: "Pintar a fachada", project: "PROJ-91")
    end

    assert_equal before, queries_in { get planning_path }
    assert_equal goal_before, queries_in { get goal_path("GOAL-91", aba: "projetos") }
  end

  test "opens a goal's page on Visão, with its numbers, why, health and plan history" do
    sign_in_as_owner
    get "/planejamento/GOAL-91"

    assert_response :success
    assert_select "h1", count: 1, text: "GOAL-91 · Primeiro ponto sem sustos"
    assert_select "header p", text: "em risco · 31% calculado · declarado 35% · horizonte 31/03/2027"
    assert_select "a[href=?]", "/planejamento", text: "← Planejamento"
    assert_equal [ "Visão", "Projetos", "Decisões e conquistas", "Exportar" ], css_select("[data-goal-tabs] a").map(&:text)
    assert_select "[data-goal-tabs] a.tab-active[aria-current=page]", text: "Visão"
    assert_select "[data-goal-numbers]" do
      assert_select "[data-computed]", text: "31%"
      assert_select "[data-declared]", text: "35%"
      assert_select "[data-late]", text: "1"
    end
    assert_select "[data-goal-why]", text: /a loja que paga as contas não pode parar durante a reforma/
    assert_select "[data-goal-why]", text: /em risco\s+PROJ-92.2 venceu há 1d \(Cardápio e precificação\)\s+vem de PROJ-92/
    assert_select "[data-plan-history] [data-empty]", text: /\ANenhuma mudança no plano deste objetivo ainda\. Cada mudança/
    assert_no_broken_text
  end

  test "lists the goal's projects and each deliverable with only its own files (L-05)" do
    sign_in_as_owner
    get goal_path("GOAL-91", aba: "projetos")

    assert_select "[data-goal-tabs] a.tab-active", text: "Projetos"
    assert_select "[data-goal-projects] [data-project]", count: 2
    assert_select "[data-project=PROJ-91]", text: /Reforma da loja\s+Você \(demo\)\s+25%/
    assert_select "[data-deliverable='PROJ-91.1'] [data-files] li[data-file]", count: 1
    assert_select "[data-deliverable='PROJ-91.1'] [data-file=SRC-0902]"
    assert_select "[data-deliverable='PROJ-92.1'] [data-file=SRC-0903]"
    assert_select "[data-deliverable='PROJ-91.3'] [data-files]", count: 0
    assert_select "[data-file=SRC-0901]", count: 0
  end

  test "lists the decisions and wins in the goal's projects" do
    acting_as(:owner) do
      Decision.make(title: "Forno misto no lugar do de lastro", decided_by: %w[ voce ], project: "PROJ-91")
      Win.record(title: "Planta aprovada pela prefeitura", ref: "PROJ-91.1", impact: "a obra pode começar")
    end
    sign_in_as_owner
    get goal_path("G91", aba: "registros")

    assert_select "[data-goal-decisions] li[data-decision]", count: 1, text: /Forno misto no lugar do de lastro/
    assert_select "[data-goal-wins] li[data-win]", count: 1, text: /Planta aprovada pela prefeitura\s+a obra pode começar/

    get goal_path("GOAL-92", aba: "registros")
    assert_select "[data-goal-decisions] p", text: /Nenhuma decisão ligada a este objetivo/
    assert_select "[data-goal-wins] [data-empty]", text: /\ANenhuma conquista ainda neste objetivo\. Quando uma tarefa/ do
      assert_select "[data-next-step]", text: I18n.t("planning.goal.wins.empty_next")
    end
  end

  test "shows where the goal's export goes by the folder's name only" do
    goals(:sem_sustos).update_columns(export_folder: "/demo/Objetivos/primeiro-ponto")
    sign_in_as_owner
    get goal_path("GOAL-91", aba: "exportar")

    assert_select "[data-export-folder]", text: "“primeiro-ponto”"
    assert_not_includes response.body, "/demo/Objetivos"

    get goal_path("GOAL-92", aba: "exportar")
    assert_select "[data-export-folder]", text: "a pasta geral das exportações"
  end

  test "answers not found for a goal Brain does not hold, and opens Visão for an unknown tab" do
    sign_in_as_owner

    get "/planejamento/GOAL-999"
    assert_response :not_found

    get goal_path("GOAL-93", aba: "nada")
    assert_select "[data-goal-tab=visao]"
    assert_select "header p", text: "depois · — calculado · não declarado · horizonte não definido"
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
