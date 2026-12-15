require "test_helper"

class Task::PlannedTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "opens a task in a project, or on a deliverable that brings its project" do
    in_project, on_deliverable = acting_as(:owner) do
      [ Task.open(title: "Pintar a fachada", project: "P91"), Task.open(title: "Pedir a lenha da primeira fornada", deliverable: "PROJ-91.3") ]
    end

    assert_equal [ projects(:reforma), nil ], [ in_project.project, in_project.deliverable ]
    assert_equal [ projects(:reforma), deliverables(:forno_instalado) ], [ on_deliverable.project, on_deliverable.deliverable ]
    assert_equal [ "PROJ-91", "PROJ-91.3" ], on_deliverable.events.sole.particulars["after"].values_at("project", "deliverable")
  end

  test "refuses a deliverable of another project, and a node that does not exist" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Task.open(title: "Pintar a fachada", project: "PROJ-92", deliverable: "PROJ-91.3") } }
    assert_equal "task_opened: o entregável PROJ-91.3 não é do projeto PROJ-92", error.message

    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { Task.open(title: "Pintar a fachada", project: "PROJ-9") } }
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { Task.open(title: "Pintar a fachada", deliverable: "PROJ-91.9") } }
    assert_empty Event.all
  end

  test "moves a task in the plan, before and after" do
    task = tasks(:forno)
    acting_as(:owner) { task.edit(deliverable: "PROJ-91.3") }
    assert_equal [ projects(:reforma), deliverables(:forno_instalado) ], [ task.project, task.deliverable ]

    acting_as(:owner) { task.edit(deliverable: nil) }
    assert_equal [ projects(:reforma), nil ], [ task.project, task.deliverable ]

    acting_as(:owner) { task.edit(project: "PROJ-92") }
    assert_equal [ { "project" => nil, "deliverable" => nil }, { "project" => "PROJ-91", "deliverable" => "PROJ-91.3" } ],
      task.events.order(:id).first.particulars.values_at("before", "after")
    assert_equal({ "project" => "PROJ-91" }, task.events.order(:id).last.particulars["before"])
  end

  test "takes a task off its deliverable when it moves to another project, or out of the plan" do
    task = tasks(:forno_novo)
    acting_as(:owner) { task.edit(project: "PROJ-92") }
    assert_equal [ projects(:cardapio_natal), nil ], [ task.project, task.deliverable ]

    acting_as(:owner) { task.edit(deliverable: "PROJ-91.3") }
    acting_as(:owner) { task.edit(project: nil) }
    assert_equal [ nil, nil ], [ task.project, task.deliverable ]
  end

  test "keeps a deliverable within the task's project" do
    task = tasks(:forno_novo)
    task.project = projects(:acordos)

    assert_not task.valid?
    assert task.errors.added?(:deliverable, :outside_project, project: "PROJ-91")
  end

  # E-08: Planejamento's "Fora do plano" lists the owner's open work attached to no project.
  test "lists the open mine tasks with no project as out of the plan" do
    assert_equal [ tasks(:forno), tasks(:centeio) ], Task.outside_plan.order(:code).to_a

    acting_as(:owner) { tasks(:forno).edit(project: "PROJ-91") }
    acting_as(:owner) { Task.open(title: "Pagar o aluguel da loja") }
    acting_as(:owner) { Task.open(title: "Cobrar o adiantamento", owner: "caio-demo") }
    acting_as(:owner) { tasks(:centeio).drop(reason: "o moinho parou de vender centeio") }

    assert_equal [ "Pagar o aluguel da loja" ], Task.outside_plan.pluck(:title)
  end

  test "weighs the same project and the same deliverable in the similarity" do
    index = Task::Similarity.new(Task.pluck(:title))
    a, b = tasks(:forno_novo).similarity_profile, tasks(:orcamento_forno).similarity_profile

    assert_equal [ "PROJ-91", "PROJ-91.3" ], [ a.project, a.deliverable ]
    assert_includes index.score(a, b).last, "mesmo projeto PROJ-91"
  end
end
