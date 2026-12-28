require "test_helper"

class Task::CloseableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "closes a task with how and outcome" do
    task = tasks(:forno)
    acting_as(:owner) { task.close(how: "limpo e testado", outcome: "forno pronto para o Natal") }

    assert task.closed?
    assert_not task.open?
    assert_equal [ "limpo e testado", "forno pronto para o Natal", Date.new(2026, 12, 14) ],
      [ task.closure.how, task.closure.outcome, task.closure.closed_on ]
    event = task.events.sole
    assert_equal "task_closed", event.action
    assert_equal({ "how" => "limpo e testado", "outcome" => "forno pronto para o Natal" }, event.particulars.slice("how", "outcome"))
  end

  # cli.py action close: `how` defaults to "concluída".
  test "closes as concluída when nobody says how" do
    task = tasks(:forno)
    acting_as(:owner) { task.close(occurred_on: Date.new(2026, 12, 13)) }

    assert_equal [ "concluída", nil, Date.new(2026, 12, 13) ], [ task.closure.how, task.closure.outcome, task.closure.closed_on ]
  end

  test "keeps how and outcome with unicode separators" do
    task = tasks(:forno)
    acting_as(:owner) { task.close(how: "limpo\u2028testado", outcome: "pronto\u0085ok\u2029") }

    assert_equal [ "limpo\u2028testado", "pronto\u0085ok\u2029" ], [ task.closure.reload.how, task.closure.outcome ]
  end

  test "refuses to close a task that is not open" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:farinha).close } }
    assert_equal "task_closed: TASK-0906 não está aberta (fechada)", error.message

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:vitrine).close } }
    assert_empty Event.all
  end

  # test_brain.py::LedgerTests::test_ids_and_close_cascade: closing marks what it unblocks and never closes it.
  test "annotates the task it unblocks and leaves it open" do
    acting_as(:owner) { tasks(:orcamento_forno).close(how: "orçamento recebido") }

    unblocked = tasks(:forno_novo).reload
    assert unblocked.open?
    assert_not unblocked.blocked?
    assert_equal "aberta", unblocked.effective_status
    assert_equal [ "desbloqueada (TASK-0903 fechada)" ], unblocked.notes.pluck(:body)
    assert_equal "system", unblocked.notes.sole.author

    event = unblocked.events.sole
    assert_equal [ "task_noted", "system", "sistema" ], [ event.action, event.presence, event.prov ]
    assert_equal %w[ TASK-0902 ], tasks(:orcamento_forno).events.sole.particulars["unblocked"]
  end

  test "says what still blocks a task one blocker of which closed" do
    acting_as(:owner) { tasks(:forno_novo).add_blocker(tasks(:das)) }
    acting_as(:owner) { tasks(:orcamento_forno).close }

    task = tasks(:forno_novo).reload
    assert task.blocked?
    assert_equal "bloqueada", task.effective_status
    assert_equal [ "TASK-0903 fechada; ainda bloqueada por TASK-0904" ], task.notes.pluck(:body)
  end

  test "takes its note off the tasks it unblocked when the close is undone, and only that one" do
    acting_as(:owner) { tasks(:das).add_blocker(tasks(:orcamento_forno)) }
    acting_as(:owner) { tasks(:forno_novo).add_blocker(tasks(:das)) }
    blocked = [ tasks(:forno_novo), tasks(:das) ]
    acting_as(:owner) { tasks(:forno_novo).add_note("Pedir a nota") }
    acting_as(:owner) { tasks(:orcamento_forno).close }
    assert_equal [ "TASK-0903 fechada; ainda bloqueada por TASK-0904", "desbloqueada (TASK-0903 fechada)" ], blocked.map { it.notes.order(:id).last.body }

    closing = tasks(:orcamento_forno).events.order(:id).last
    acting_as(:owner) { closing.undo }
    assert_equal [ [ "Pedir a nota" ], [] ], blocked.map { it.notes.reload.pluck(:body) }

    acting_as(:owner) { tasks(:orcamento_forno).events.order(:id).last.undo }
    assert_equal [ 2, 1 ], blocked.map { it.notes.reload.size }
  end

  test "takes its note off a task that changed since, and leaves his own of the same words" do
    acting_as(:owner) { tasks(:orcamento_forno).close }
    acting_as(:owner) { tasks(:forno_novo).edit(priority: "alta") }
    acting_as(:owner) { tasks(:forno_novo).add_note("desbloqueada (TASK-0903 fechada)") }

    acting_as(:owner) { tasks(:orcamento_forno).events.order(:id).last.undo }
    assert_equal [ [ "owner", "desbloqueada (TASK-0903 fechada)" ] ], tasks(:forno_novo).notes.reload.pluck(:author, :body)
    assert_equal "alta", tasks(:forno_novo).reload.priority
  end

  test "undoes a close whose note he had already taken off" do
    acting_as(:owner) { tasks(:orcamento_forno).close }
    acting_as(:owner) { tasks(:forno_novo).remove_note(tasks(:forno_novo).notes.sole) }

    acting_as(:owner) { tasks(:orcamento_forno).events.order(:id).last.undo }
    assert tasks(:orcamento_forno).reload.open?
    assert_empty tasks(:forno_novo).notes.reload
  end

  test "annotates only the open tasks it unblocks" do
    acting_as(:owner) do
      tasks(:vitrine).add_blocker(tasks(:forno))
      tasks(:forno).close
    end

    assert_empty tasks(:vitrine).notes
  end

  test "annotates as the system while an unattended run closes" do
    acting_as(:unattended) { tasks(:orcamento_forno).close(evidence: evidences(:dono_disse), prov: "doc", source: "SRC-0002") }

    assert_equal [ "autosync", "system" ], [ tasks(:orcamento_forno).events.sole.actor_kind, tasks(:forno_novo).events.sole.actor_kind ]
  end

  test "closes nothing when the closing is refused" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { tasks(:orcamento_forno).close(prov: "observado") } }

    assert tasks(:orcamento_forno).reload.open?
    assert_nil tasks(:orcamento_forno).closure
    assert_empty tasks(:forno_novo).notes
    assert_empty Event.all
  end
end
