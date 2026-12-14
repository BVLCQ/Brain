require "test_helper"

# "Depois": put off on purpose. Out of the focus and of "esta semana", and never late (cli.py action update --park).
class Task::ParkableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "parks and unparks a task" do
    task = tasks(:cardapio)
    acting_as(:owner) { task.park }

    assert task.parked?
    assert_not task.late?
    assert_equal 0, task.days_late

    acting_as(:owner) { task.unpark }
    assert_not task.parked?
    assert task.late?
    assert_equal %w[ task_parked task_unparked ], task.events.order(:id).pluck(:action)
  end

  test "is parked only while open" do
    acting_as(:owner) do
      tasks(:centeio).close
    end

    assert_not tasks(:centeio).parked?
  end

  test "refuses to park what is parked, unpark what is not, or park a closed task" do
    acting_as(:owner) do
      assert_raises(Brain::Error::Validation) { tasks(:centeio).park }
      assert_raises(Brain::Error::Validation) { tasks(:forno).unpark }
      assert_raises(Brain::Error::Validation) { tasks(:farinha).park }
    end
    assert_empty Event.all
  end

  # schema.py: parked is the owner's alone — putting off on purpose is his decision.
  test "refuses parking from an agent speaking for itself or the system" do
    [ :agent, :system ].each do |who|
      error = assert_raises(Brain::Error::Validation, who.inspect) { acting_as(who) { tasks(:forno).park(**provenance_of(who)) } }

      assert_equal "task_parked: adiar (\"Depois\") é só do dono — adiar de propósito é decisão dele", error.message
    end
  end

  test "refuses parking while nobody is present" do
    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { tasks(:centeio).unpark(prov: "doc") } }

    assert_equal "task_unparked: proibido no noturno — exige o dono presente (aprovação/envio/publicação)", error.message
    assert tasks(:centeio).reload.parked?
  end
end
