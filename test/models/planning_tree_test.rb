require "test_helper"

# Planejamento (K-01, E-08; Brain 2's model goals and projects): goals → projects → deliverables, computed, and the open
# work attached to no project.
class PlanningTreeTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "lays out goals, projects and deliverables in code order" do
    tree = PlanningTree.new

    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 ], tree.goals.map(&:id)
    assert_equal [ %w[ PROJ-91 PROJ-92 ], %w[ PROJ-93 ], %w[ PROJ-94 ] ], tree.goals.map { it.projects.map(&:id) }
    assert_equal %w[ PROJ-91.1 PROJ-91.2 PROJ-91.3 PROJ-91.4 ], tree.goals.first.projects.first.deliverables.map(&:id)
  end

  test "computes each goal's progress and health, with the declared value beside it" do
    goal = PlanningTree.new.goals.first

    assert_equal [ 31, "em-risco", "PROJ-92", "PROJ-92.2 venceu há 1d (Cardápio e precificação)" ],
      [ goal.progress.pct, goal.health.level, goal.health.from, goal.health.reason ]
    assert_equal({ pct: 35, date: Date.new(2026, 12, 13), note: "a obra adiantou" }, goal.declared)
  end

  test "computes each project's progress, health, late deliverables and next one due" do
    reforma, cardapio = PlanningTree.new.goals.first.projects

    assert_equal [ 25, "atencao", [], "PROJ-91.3" ], [ reforma.progress.pct, reforma.health.level, reforma.late, reforma.next_due.id ]
    assert_equal [ %w[ PROJ-92.2 ], "voce" ], [ cardapio.late, reforma.owner ]
    assert_nil reforma.declared
  end

  test "gives each deliverable its lateness and only its own files (L-05)" do
    deliverables = PlanningTree.new.goals.first.projects.flat_map(&:deliverables)

    assert_equal [ [ "PROJ-91.1", "feito", 0, -8, 1 ], [ "PROJ-91.2", "cancelado", 0, nil, 0 ], [ "PROJ-91.3", "nao-iniciado", 0, 4, 0 ],
      [ "PROJ-91.4", "nao-iniciado", 0, 32, 0 ], [ "PROJ-92.1", "feito", 0, -5, 1 ], [ "PROJ-92.2", "nao-iniciado", 1, -1, 0 ] ],
      deliverables.map { it.to_h.values_at(:id, :status, :overdue_days, :due_in, :file_count) }
  end

  test "lists the owner's open tasks in no project as outside the plan (E-08)" do
    assert_equal %w[ TASK-0901 TASK-0905 ], PlanningTree.new.outside_plan.map(&:id)
  end

  test "names the projects' owners by the slug each node keeps" do
    projects = PlanningTree.new.goals.flat_map(&:projects)

    assert_equal({ "voce" => "Você (demo)", "marina-demo" => "Marina-demo" }, PlanningTree.owner_names(projects))
    assert_empty PlanningTree.owner_names([])
  end

  test "reads the same tree for every presence" do
    trees = PRESENCE_CASES.keys.map { |who| acting_as(who) { PlanningTree.new.to_h } }

    assert_equal 1, trees.uniq.size
  end

  test "asks the database no more as tasks and deliverables grow" do
    before = queries_in { PlanningTree.new.to_h }
    acting_as(:owner) do
      projects(:acordos).add_deliverable(title: "Queijo da serra no cardápio", due: "2027-01-20")
      [ "Assar broas", "Fatiar pão de forma" ].each { Task.open(title: it, project: "PROJ-93") }
    end

    assert_equal before, queries_in { PlanningTree.new.to_h }
  end
end
