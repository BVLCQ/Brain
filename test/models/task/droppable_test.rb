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

  # Q-38: nobody is asked why, whoever may drop, and a blank is no reason.
  test "drops without a reason, and keeps none" do
    { owner: nil, relay: " \u2028\u0085 " }.each do |who, reason|
      task = acting_as(:owner) { Task.open(title: "Lavar as assadeiras de #{who}") }
      acting_as(who) { reason ? task.drop(reason:) : task.drop }

      assert_equal [ "descartada", nil ], [ task.status, task.drop_reason ], who.to_s
      assert_equal({ "before" => { "status" => "aberta" } }, task.events.order(:id).last.particulars, who.to_s)
    end
  end

  test "keeps an agent alone and an unattended run from dropping, with a reason or without" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      [ {}, { reason: "não faz mais sentido" } ].each do |given|
        assert_raises(refusal, "#{who} #{given}") { acting_as(who) { Task.find(tasks(:das).id).drop(**given, **provenance_of(who)) } }
      end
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
