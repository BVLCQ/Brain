require "test_helper"

class Task::InvolvingTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "involves and uninvolves a person given by any name" do
    task = tasks(:forno)
    acting_as(:owner) { task.involve("Heitor") }

    assert_equal [ people(:heitor_demo) ], task.people.to_a
    assert_equal [ "task_involved", { "person" => "heitor-demo" } ], [ task.events.sole.action, task.events.sole.particulars ]

    acting_as(:owner) { task.uninvolve(people(:heitor_demo)) }
    assert_empty task.people.reload
    assert_equal "task_uninvolved", task.events.order(:id).last.action
  end

  test "involves the person a merged one lives in" do
    duplicate = Person.create!(slug: "sonia-demo-2", name: "Sônia-demo Duplicada", merged_into: people(:sonia_demo))
    acting_as(:owner) { tasks(:forno).involve(duplicate) }

    assert_equal [ people(:sonia_demo) ], tasks(:forno).people.to_a
  end

  test "refuses to involve someone twice, or uninvolve someone not involved" do
    acting_as(:owner) do
      assert_raises(ActiveRecord::RecordInvalid) { tasks(:cardapio).involve("marina-demo") }

      error = assert_raises(Brain::Error::Validation) { tasks(:cardapio).uninvolve("caio-demo") }
      assert_equal "task_uninvolved: caio-demo não está envolvida em TASK-0908", error.message
    end
    assert_empty Event.all
  end

  test "refuses an ambiguous person and names the candidates" do
    error = assert_raises(Brain::Error::Ambiguous) { acting_as(:owner) { tasks(:forno).involve("Chef-demo") } }

    assert_equal %w[ heitor-demo marina-demo ], error.details[:candidates].sort
  end
end
