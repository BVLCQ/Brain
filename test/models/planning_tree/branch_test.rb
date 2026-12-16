require "test_helper"

# Planejamento one branch at a time (the owner's pick F of `planejamento`): which goal, project and deliverable open,
# the tasks of each, where each task stands, and the chosen deliverable's own files (L-05).
class PlanningTree::BranchTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "opens the first goal's first project on the first deliverable with open work" do
    branch = PlanningTree::Branch.new

    assert_equal [ "GOAL-91", "PROJ-91", "PROJ-91.3" ], [ branch.goal.id, branch.project.id, branch.deliverable.id ]
  end

  test "chooses the project and goal of a deliverable, and the goal of a project, from any form of their code" do
    assert_equal [ "GOAL-91", "PROJ-92", "PROJ-92.1" ], PlanningTree::Branch.new(deliverable: "P92.1").to_h.values_at(:goal, :project, :deliverable)
    assert_equal [ "GOAL-92", "PROJ-93", "PROJ-93.1" ], PlanningTree::Branch.new(project: "proj-93").to_h.values_at(:goal, :project, :deliverable)
    assert_equal [ "GOAL-92", "PROJ-93" ], PlanningTree::Branch.new(goal: "G92").to_h.values_at(:goal, :project)
  end

  test "falls back to the first not cancelled, then to none, when no deliverable has open work" do
    assert_equal "PROJ-92.1", PlanningTree::Branch.new(project: "PROJ-92").deliverable.id
    acting_as(:owner) { deliverables(:receitas_testadas).mark("cancelado") }

    assert_equal "PROJ-92.2", PlanningTree::Branch.new(project: "PROJ-92").deliverable.id
    assert_equal [ "GOAL-93", "PROJ-94", nil ], PlanningTree::Branch.new(goal: "GOAL-93").to_h.values_at(:goal, :project, :deliverable)
  end

  test "ignores a code that names nothing in the tree" do
    assert_equal [ "GOAL-91", "PROJ-91" ], PlanningTree::Branch.new(goal: "GOAL-999", project: "chat").to_h.values_at(:goal, :project)
  end

  test "lists the chosen deliverable's tasks and the project's tasks on no deliverable, with where each stands" do
    branch = PlanningTree::Branch.new

    assert_equal [ [ "TASK-0902", "bloqueada", nil ] ], branch.deliverable_tasks.map { [ it.id, it.state, it.due ] }
    assert_equal [ [ "TASK-0903", "waiting", "Caio-demo", true ] ], branch.loose_tasks.map { [ it.id, it.state, it.owner, it.due_suggested ] }
    assert_equal [ [ "TASK-0908", "fazendo", 2 ] ], PlanningTree::Branch.new(project: "PROJ-92").loose_tasks.map { [ it.id, it.state, it.overdue_days ] }
  end

  test "puts the open tasks first, by due date, the done ones after and the dropped ones nowhere" do
    acting_as(:owner) do
      Task.open(title: "Conferir a ventilação do forno", deliverable: "PROJ-91.3", due_on: "2026-12-20")
      Task.open(title: "Medir o espaço do forno", deliverable: "PROJ-91.3", due_on: "2026-12-15").close
      Task.open(title: "Ligar para o fornecedor", deliverable: "PROJ-91.3").drop(reason: "resolvido por mensagem")
    end

    assert_equal [ "Conferir a ventilação do forno", "Encomendar o forno novo", "Medir o espaço do forno" ],
      PlanningTree::Branch.new.deliverable_tasks.map(&:title)
    assert_equal [ "aberta", "bloqueada", "fechada" ], PlanningTree::Branch.new.deliverable_tasks.map(&:state)
  end

  test "counts each deliverable's and each project's tasks: done, open, late and blocked" do
    branch = PlanningTree::Branch.new

    assert_equal({ total: 1, done: 0, open: 1, late: 0, blocked: 1 }, branch.deliverable_count("PROJ-91.3").to_h)
    assert_equal 0, branch.deliverable_count("PROJ-91.1").total
    assert_equal [ 2, 1 ], [ branch.project_count("PROJ-91").open, branch.project_count("PROJ-92").late ]
  end

  test "gives the chosen deliverable only its own files (L-05)" do
    assert_equal %w[ SRC-0902 ], PlanningTree::Branch.new(deliverable: "PROJ-91.1").files.map(&:id)
    assert_empty PlanningTree::Branch.new(deliverable: "PROJ-91.3").files
  end

  test "totals the tree: goals, projects, deliverables and the late ones" do
    assert_equal({ goals: 3, projects: 4, deliverables: 8, late: 1 }, PlanningTree::Branch.new.totals)
  end

  test "reads the same branch for every presence" do
    branches = PRESENCE_CASES.keys.map { |who| acting_as(who) { PlanningTree::Branch.new(deliverable: "PROJ-91.1").to_h } }

    assert_equal 1, branches.uniq.size
  end

  test "asks the database no more as tasks and deliverables grow" do
    before = queries_in { PlanningTree::Branch.new.to_h }
    acting_as(:owner) do
      projects(:reforma).add_deliverable(title: "Bancada fria instalada", due: "2027-01-20")
      [ "Assar broas", "Fatiar pão de forma" ].each { Task.open(title: it, deliverable: "PROJ-91.3") }
      Task.open(title: "Pintar a fachada", project: "PROJ-91")
    end

    assert_equal before, queries_in { PlanningTree::Branch.new.to_h }
  end
end
