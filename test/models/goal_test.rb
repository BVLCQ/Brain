require "test_helper"

class GoalTest < ActiveSupport::TestCase
  include TaskTestHelper

  # test_brain.py::PlanAddTests::test_ids_placement_and_gate: goals and projects take the next code, unpadded, and each
  # leaves its plan change with the owner's approval.
  test "adds a goal and a project with codes without padding, and records each as a plan change" do
    goal, project = acting_as(:owner) do
      goal = Goal.add(title: "Outro goal", horizon: "2027-01-01", why: "vender para cafés")
      [ goal, goal.add_project(title: "Segundo", owner: "marina-demo") ]
    end

    assert_equal [ "GOAL-1", "PROJ-1" ], [ goal.code, project.code ]
    assert_equal [ Date.new(2027, 1, 1), "vender para cafés", "ativo" ], [ goal.horizon_on, goal.why, goal.status ]
    assert_equal [ goal, people(:marina_demo), "ativo" ], [ project.goal, project.owner, project.status ]

    assert_equal [ [ "GOAL-1", "added", "GOAL-1 goal criado: Outro goal", "vender para cafés" ],
      [ "PROJ-1", "added", "PROJ-1 projeto criado sob GOAL-1: Segundo", "novo projeto sob GOAL-1" ] ],
      PlanChange.chronologically.map { [ it.node_code, it.kind, it.diff, it.reason ] }
    assert_equal %w[ goal_added project_added ], Event.order(:id).pluck(:action)
    assert_equal({ "presence" => "owner" }, goal.events.sole.particulars["approval"])
    assert_equal "GOAL-1", project.events.sole.particulars.dig("after", "goal")
  end

  test "writes Brain 2's PLANNING/log.md line for each change" do
    acting_as(:relay) { Goal.add(title: "Outro goal", reason: "pedido da Marina-demo", evidence: "SRC-0001") }
    acting_as(:owner) { goals(:sem_sustos).revise(title: "Loja sem sustos") }

    assert_equal [ "2026-12-14 · GOAL-1 goal criado: Outro goal · pedido da Marina-demo · evidência: SRC-0001 · aprovado: \"pode registrar\"",
      "2026-12-14 · GOAL-91 editado · título: Primeiro ponto sem sustos → Loja sem sustos · edição de GOAL-91 · evidência: — · aprovado: \"na sessão do dono\"" ],
      PlanChange.chronologically.map(&:log_line)
  end

  test "refuses a title that is empty or more than one line, and a horizon it cannot read" do
    [ nil, "", " ", "Primeira linha\nsegunda", "a\u2028b", "a\u0085b" ].each do |title|
      error = assert_raises(Brain::Error::Validation, title.inspect) { acting_as(:owner) { Goal.add(title:) } }
      assert_equal "goal_added: título: use uma linha só, não vazia", error.message
    end
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Goal.add(title: "Outro", horizon: "2027-13-01") } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { goals(:sem_sustos).add_project(title: " ") } }

    assert_empty PlanChange.all
    assert_empty Event.all
  end

  # Legacy codes are read on input, and what is created next is written in the current form (IdsTests).
  test "finds goals and projects by any form of their code" do
    assert_equal goals(:sem_sustos), Goal.find_by_code!("G91")
    assert_equal projects(:reforma), Project.find_by_code!("p91")
    assert_raises(ActiveRecord::RecordNotFound) { Goal.find_by_code!("GOAL-9") }
  end

  # test_brain.py::PlanAddTests::test_edit_gate_and_factual.
  test "revises a goal, with each change in the diff, before and after" do
    goal = goals(:sem_sustos)
    acting_as(:owner) { goal.revise(title: "Goal renomeado", horizon: "2027-03-01", status: "congelado", reason: "pausa") }

    assert_equal [ "Goal renomeado", Date.new(2027, 3, 1), "congelado" ], [ goal.title, goal.horizon_on, goal.status ]
    change = PlanChange.sole
    assert_equal "GOAL-91 editado · título: Primeiro ponto sem sustos → Goal renomeado; status: ativo → congelado; " \
      "horizonte: 2027-03-31 → 2027-03-01", change.diff
    assert_equal [ "revised", "pausa" ], [ change.kind, change.reason ]
    assert_equal({ "title" => "Primeiro ponto sem sustos", "status" => "ativo", "horizon" => "2027-03-31" }, goal.events.sole.particulars["before"])
  end

  test "revises the why and the export folder, and clears them" do
    goal = goals(:produtores)
    acting_as(:owner) { goal.revise(why: "pão com farinha da região", export_folder: "Planejamento/Produtores") }
    acting_as(:owner) { goal.revise(why: "", export_folder: " ") }

    assert_equal [ nil, nil ], [ goal.why, goal.export_folder ]
    assert_equal [ "GOAL-92 editado · por quê: — → pão com farinha da região; pasta da exportação: — → Planejamento/Produtores",
      "GOAL-92 editado · por quê: pão com farinha da região → —; pasta da exportação: Planejamento/Produtores → —" ],
      PlanChange.chronologically.pluck(:diff)
  end

  test "records nothing when a revision changes nothing" do
    acting_as(:owner) { goals(:sem_sustos).revise(title: " Primeiro ponto sem sustos ", status: "Ativo") }

    assert_empty PlanChange.all
    assert_empty Event.all
  end

  test "refuses a field the goal does not have" do
    assert_raises(ArgumentError) { acting_as(:owner) { goals(:sem_sustos).revise(due: "2026-12-01") } }
    assert_raises(ArgumentError) { acting_as(:owner) { goals(:sem_sustos).revise(code: "GOAL-1") } }
  end

  # test_brain.py::PlanAddTests::test_edit_status_vocabulario: ativo · congelado · depois · finalizado; the old names
  # are read on input and never written.
  test "takes Brain 2's status vocabulary and its older names" do
    goal = goals(:sem_sustos)

    acting_as(:owner) { goal.revise(status: "depois") }
    assert_equal "depois", goal.status
    acting_as(:owner) { goal.revise(status: "Fechado") }
    assert_equal "finalizado", goal.status
    acting_as(:owner) { goal.revise(status: "ativa") }
    assert_equal "ativo", goal.status

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { goal.revise(status: "arquivado") } }
    assert_equal "goal_revised: status: use ativo, congelado, depois, finalizado", error.message
    assert_equal "ativo", goal.reload.status
  end

  # test_plan_remove.py: a goal without history goes with what lives inside it; its codes stay taken.
  test "removes a goal without history, with its projects and deliverables, and never reuses their codes" do
    acting_as(:owner) do
      goal = Goal.add(title: "Criado por engano")
      goal.add_project(title: "Projeto do engano").add_deliverable(title: "Entregável do engano")
      goal.remove(reason: "criado por engano")
    end

    assert_not Goal.exists?(code: "GOAL-1")
    assert_not Project.exists?(code: "PROJ-1")
    assert_not Deliverable.exists?(code: "PROJ-1.1")
    change = PlanChange.chronologically.last
    assert_equal [ "removed", "GOAL-1 goal removido: Criado por engano (com 2 itens dentro: PROJ-1, PROJ-1.1)", "criado por engano" ],
      [ change.kind, change.diff, change.reason ]
    assert_equal [ "PROJ-1", "PROJ-1.1" ], Event.where(action: "goal_removed").sole.particulars["removed"]

    goal, project = acting_as(:owner) { [ Goal.add(title: "Outro"), goals(:produtores).add_project(title: "Outro projeto") ] }
    assert_equal [ "GOAL-2", "PROJ-2" ], [ goal.code, project.code ]
  end

  test "removes a project and leaves its siblings" do
    acting_as(:owner) do
      goal = Goal.add(title: "Criado por engano")
      [ goal.add_project(title: "Errado"), goal.add_project(title: "Irmão") ].first.remove
    end

    assert_equal [ "PROJ-2" ], Goal.find_by_code!("GOAL-1").projects.pluck(:code)
    assert_equal "PROJ-1 project removido: Errado", PlanChange.chronologically.last.diff
  end

  # test_plan_remove.py::test_history_in_the_ledger_refuses: what happened stays; the way out of sight is a status.
  test "refuses to remove a goal or project with history" do
    [ goals(:sem_sustos), projects(:reforma), projects(:cardapio_natal) ].each { assert it.history?, it.code }
    [ goals(:segundo_ponto), projects(:acordos) ].each { assert_not it.history?, it.code }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { goals(:sem_sustos).remove } }
    assert_match(/\Agoal_removed: GOAL-91 tem histórico .* mude o status para finalizado, congelado ou depois\z/, error.message)
    assert Goal.exists?(code: "GOAL-91")
    assert_empty PlanChange.all
  end

  test "counts as history what happened to a node or cites it, and not the shaping of the tree" do
    project = acting_as(:owner) { Goal.add(title: "Novo").add_project(title: "Novo projeto") }
    deliverable = acting_as(:owner) { project.add_deliverable(title: "Primeiro") }
    acting_as(:owner) { project.revise(title: "Renomeado") }
    acting_as(:owner) { deliverable.revise(weight: 2) }
    assert_not project.goal.history?

    acting_as(:owner) { deliverable.mark("em-andamento") }
    assert project.reload.history?
    assert project.goal.history?
  end

  test "counts a task, a decision, a win, a document or a declared progress as history" do
    {
      task: ->(project) { Task.open(title: "Pesar a manteiga francesa", deliverable: project.add_deliverable(title: "Massa folhada")) },
      decision: ->(project) { Decision.make(title: "Comprar do moinho", decided_by: "eu", project: project.code) },
      win: ->(project) { Win.record(title: "Primeira entrega", ref: project.code) },
      progress: ->(project) { project.declare_progress(10) },
      citation: ->(project) { tasks(:forno).edit(link: project.code) }
    }.each do |kind, act|
      project = acting_as(:owner) { Goal.add(title: "Goal de #{kind}").add_project(title: "Projeto de #{kind}") }
      assert_not project.history?, kind

      acting_as(:owner) { act.(project) }
      assert project.history?, kind
    end
  end
end
