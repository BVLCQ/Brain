require "test_helper"

class Task::ReopenableTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "reopens a closed task with a reason and forgets the closure" do
    task = tasks(:farinha)
    acting_as(:owner) { task.reopen(reason: "veio farinha errada") }

    assert task.open?
    assert_equal "aberta", task.status
    assert_nil task.reload.closure
    assert_equal({ "reason" => "veio farinha errada", "before" => { "status" => "fechada", "how" => "comprada no atacado",
      "outcome" => "10 sacos de 25 kg no estoque", "closed_on" => "2026-12-09" } }, task.events.sole.particulars)
  end

  test "reopens a dropped task and forgets the drop reason" do
    task = tasks(:vitrine)
    acting_as(:owner) { task.reopen(reason: "a reforma atrasou") }

    assert_equal [ "aberta", nil ], [ task.status, task.drop_reason ]
  end

  test "refuses to reopen without a reason" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:farinha).reopen(reason: " ") } }

    assert_equal "task_reopened: motivo obrigatório", error.message
    assert tasks(:farinha).reload.closed?
  end

  test "refuses to reopen an open task" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { tasks(:cardapio).reopen(reason: "x") } }

    assert_equal "task_reopened: TASK-0908 já está aberta", error.message
    assert_equal "fazendo", tasks(:cardapio).reload.status
  end

  test "blocks again what a reopened blocker blocks" do
    acting_as(:owner) do
      tasks(:orcamento_forno).close
      tasks(:orcamento_forno).reopen(reason: "o orçamento veio incompleto")
    end

    assert tasks(:forno_novo).blocked?
  end
end
