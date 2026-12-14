require "test_helper"

class Task::DroppableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "drops a task with a reason" do
    task = tasks(:das)
    acting_as(:owner) { task.drop(reason: "a Sônia-demo já conferiu") }

    assert task.dropped?
    assert_not task.open?
    assert_equal [ "descartada", "a Sônia-demo já conferiu" ], [ task.status, task.drop_reason ]
    assert_equal({ "reason" => "a Sônia-demo já conferiu", "before" => { "status" => "aberta" } },
      task.events.sole.particulars)
  end

  test "refuses to drop without a reason" do
    [ nil, "", " \u2028 " ].each do |reason|
      error = assert_raises(Brain::Error::Validation, reason.inspect) { acting_as(:owner) { tasks(:das).drop(reason:) } }

      assert_equal "task_dropped: motivo obrigatório", error.message
    end
    assert tasks(:das).reload.open?
  end

  test "refuses to drop a task that is not open" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:vitrine).drop(reason: "de novo") } }

    assert_equal "task_dropped: TASK-0907 não está aberta (descartada)", error.message
  end

  # A dropped blocker stops blocking (state.blocked counts open blockers), without the closing's note.
  test "unblocks what it blocked, without a note" do
    acting_as(:owner) { tasks(:orcamento_forno).drop(reason: "Caio-demo desistiu") }

    assert_not tasks(:forno_novo).blocked?
    assert_empty tasks(:forno_novo).notes
  end
end
