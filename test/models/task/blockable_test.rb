require "test_helper"

# Blockers (G-10): one TaskBlock row says both that a task is blocked by another and that the other unblocks it.
class Task::BlockableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reads a block from both sides" do
    assert_equal [ tasks(:orcamento_forno) ], tasks(:forno_novo).blocked_by.to_a
    assert_equal [ tasks(:forno_novo) ], tasks(:orcamento_forno).unblocks.to_a
  end

  test "is blocked while an open task blocks it" do
    assert tasks(:forno_novo).blocked?
    assert_not tasks(:orcamento_forno).blocked?
    assert_not tasks(:forno).blocked?
  end

  test "adds and removes a blocker given as a task or a code" do
    task = tasks(:forno)
    acting_as(:owner) { task.add_blocker("A-0904") }

    assert_equal [ tasks(:das) ], task.blocked_by.to_a
    assert task.blocked?
    assert_equal [ "task_blocked", { "blocked_by" => "TASK-0904" } ], [ task.events.sole.action, task.events.sole.particulars ]

    acting_as(:owner) { task.remove_blocker(tasks(:das)) }
    assert_empty task.blocked_by.reload
    assert_equal "task_unblocked", task.events.order(:id).last.action
  end

  test "refuses a task blocking itself" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:forno).add_blocker(tasks(:forno)) } }

    assert_equal "task_blocked: TASK-0901 não pode bloquear a si mesma", error.message
  end

  test "refuses the same blocker twice, and removing one that is not there" do
    acting_as(:owner) do
      assert_raises(ActiveRecord::RecordInvalid) { tasks(:forno_novo).add_blocker(tasks(:orcamento_forno)) }

      error = assert_raises(Brain::Error::Validation) { tasks(:forno).remove_blocker(tasks(:das)) }
      assert_equal "task_unblocked: TASK-0901 não é bloqueada por TASK-0904", error.message
    end
    assert_empty Event.all
  end

  test "refuses a blocker nobody knows" do
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { tasks(:forno).add_blocker("TASK-0999") } }
  end

  test "keeps the self-block out of the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      TaskBlock.new(blocker: tasks(:forno), blocked: tasks(:forno)).save(validate: false)
    end
  end
end
