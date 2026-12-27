require "test_helper"

# The tree as an agent reads it (`plan.tree`): the page's own nodes, whole while they fit, and a bound that lets go of
# what is over first and says how much it left out.
class PlanningTree::ListingTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "lists the nodes Planejamento's page reads, whole while they fit" do
    listing = PlanningTree::Listing.new

    assert_equal PlanningTree.new.goals, listing.goals
    assert_equal PlanningTree.new.outside_plan, listing.outside_plan
    assert_equal({ goals: 3, projects: 4, deliverables: 8, outside_plan: 2 }, listing.totals)
    assert_equal({ goals: 0, projects: 0, deliverables: 0, outside_plan: 0 }, listing.left_out)
    assert_not listing.cut?
    assert_empty listing.ways_to_the_rest
  end

  test "lists one goal's branch, or one project's, and counts that branch alone" do
    goal = PlanningTree::Listing.new(goal: goals(:sem_sustos))
    assert_equal [ [ "GOAL-91", %w[ PROJ-91 PROJ-92 ] ] ], goal.goals.map { [ it.id, it.projects.map(&:id) ] }
    assert_equal({ goals: 1, projects: 2, deliverables: 6, outside_plan: 0 }, goal.totals)
    assert_empty goal.outside_plan

    project = PlanningTree::Listing.new(project: projects(:cardapio_natal))
    assert_equal [ [ "GOAL-91", %w[ PROJ-92 ] ] ], project.goals.map { [ it.id, it.projects.map(&:id) ] }
    assert_equal({ goals: 1, projects: 1, deliverables: 2, outside_plan: 0 }, project.totals)
    assert_not project.cut?
  end

  test "cuts each kind at its own limit, lets go of what is over first, and keeps the tree's order" do
    # PROJ-91.1 is done and PROJ-91.2 cancelled: four of the eight still ask for work ahead of them.
    listing = PlanningTree::Listing.new(limits: { deliverables: 4 })
    kept = listing.goals.flat_map(&:projects).flat_map(&:deliverables)

    assert_equal 4, kept.size
    assert_empty kept.map(&:status) & %w[ feito cancelado ]
    assert_equal kept.map(&:id).sort, kept.map(&:id)
    assert_equal [ 4, 8 ], [ listing.left_out[:deliverables], listing.totals[:deliverables] ]
    assert listing.cut?

    projects(:reforma).update_columns(status: "finalizado")
    assert_equal %w[ PROJ-92 PROJ-93 PROJ-94 ], PlanningTree::Listing.new(limits: { projects: 3 }).goals.flat_map(&:projects).map(&:id)

    goals(:sem_sustos).update_columns(status: "finalizado")
    listing = PlanningTree::Listing.new(limits: { goals: 2 })
    assert_equal %w[ GOAL-92 GOAL-93 ], listing.goals.map(&:id)
    assert_equal({ goals: 1, projects: 2, deliverables: 6, outside_plan: 0 }, listing.left_out, "what was under a goal left out is left out too")

    assert_equal [ 1, 1 ], PlanningTree::Listing.new(limits: { outside_plan: 1 }).then { [ it.outside_plan.size, it.left_out[:outside_plan] ] }
    assert_equal [ [ :outside_plan ], [] ], PlanningTree::Listing.new(limits: { outside_plan: 1 }).then { [ it.ways_to_the_rest, it.goals_left_out ] }
  end

  test "keeps a finished one it has room for where the tree has it, between two that go on" do
    goals(:sem_sustos).dup.update!(code: "GOAL-94", title: "Vender pelo telefone")
    Goal.where(code: %w[ GOAL-92 GOAL-94 ]).update_all(status: "finalizado")
    tree = PlanningTree.new.goals.map(&:id)
    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 GOAL-94 ], tree

    listing = PlanningTree::Listing.new(limits: { goals: 3 })
    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 ], listing.goals.map(&:id)
    assert_equal %w[ GOAL-94 ], listing.goals_left_out
    assert_equal [ :plan ], listing.ways_to_the_rest
  end

  test "says how many children each node has, those left out included" do
    listing = PlanningTree::Listing.new(limits: { projects: 1, deliverables: 1 })

    assert_equal [ 2, 1 ], [ listing.children_of("GOAL-91"), listing.goals.first.projects.size ]
    assert_equal [ 4, 1 ], [ listing.children_of("PROJ-91"), listing.goals.first.projects.first.deliverables.size ]
  end

  test "fits a node exactly at the limit, and an empty plan" do
    assert_not PlanningTree::Listing.new(limits: { goals: 3, projects: 4, deliverables: 8, outside_plan: 2 }).cut?

    ActiveRecord::Base.connection.disable_referential_integrity { [ Task, Artifact, ProgressDeclaration, Deliverable, Project, Goal ].each(&:delete_all) }
    listing = PlanningTree::Listing.new
    assert_equal [ [], [], false ], [ listing.goals, listing.outside_plan, listing.cut? ]
  end
end
