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

  # Q-38: nobody is asked why, whoever may reopen, and a blank is no reason.
  test "reopens without a reason, and keeps none" do
    { farinha: [ :owner, nil ], vitrine: [ :relay, " \u2028\u0085 " ] }.each do |name, (who, reason)|
      task = tasks(name)
      acting_as(who) { reason ? task.reopen(reason:) : task.reopen }

      assert task.open?, who.to_s
      assert_equal %w[ before ], task.events.sole.particulars.keys, who.to_s
    end
  end

  test "keeps an agent alone and an unattended run from reopening, with a reason or without" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      [ {}, { reason: "veio farinha errada" } ].each do |given|
        assert_raises(refusal, "#{who} #{given}") { acting_as(who) { Task.find(tasks(:farinha).id).reopen(**given, **provenance_of(who)) } }
      end
    end
    assert tasks(:farinha).reload.closed?
  end

  # The undo of a reopening puts back what was there: a task dropped with no reason has none, not Brain's word for one.
  test "puts a task back dropped as it was when its reopening is undone, with its reason or with none" do
    { nil => nil, "a reforma já resolve" => "a reforma já resolve" }.each do |given, kept|
      task = acting_as(:owner) { Task.open(title: "Limpar a coifa #{given}") }
      acting_as(:owner) do
        task.drop(reason: given)
        task.reopen
        task.events.order(:id).last.undo
      end

      assert_equal [ "descartada", kept ], task.reload.then { [ it.status, it.drop_reason ] }
      assert_equal [ kept ], task.events.order(:id).last.particulars.values_at("reason")
    end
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
