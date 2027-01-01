require "test_helper"

# The counts Brain 2's `brain status` and `brain_overview` answer (Brain 2's model.counts): the owner's open tasks by
# what ails them, what others owe him and what he watches, the wins and decisions of the last thirty days, and what waits
# for his word, each key in Brain 2's order.
class CountsTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  test "counts the owner's open tasks by what ails them, what others owe, the month and what waits for his word" do
    assert_equal Counts::KEYS, Counts.new.to_h.keys
    assert_equal({ mine_open: 3, mine_overdue: 1, mine_due_7d: 1, mine_blocked: 1, waiting_open: 1, watching_open: 1, wins_30d: 4, decisions_30d: 3,
      proposals_open: 3, questions_open: 2, outbox_pending: 0, feedback_pending: 0, mine_no_due: 1, mine_no_effort: 2 }, Counts.new.to_h)
  end

  test "counts a parked task neither among the open ones, nor late, nor due soon, and a decision of the future among the last ones" do
    # Nobody records one of a day to come (P4-18); Brain 2's may bring it.
    acting_as(:owner) { Decision.make(title: "Abrir em janeiro", decided_by: "eu", prov: "declarado") }.update_columns(decided_on: Current.today + 10)
    acting_as(:owner) { Decision.make(title: "Decisão velha", decided_by: "eu", prov: "declarado", occurred_on: Current.today - 31) }

    counts = Counts.new.to_h
    assert_equal 4, counts[:decisions_30d], "ten days ahead counts, thirty-one back does not"
    assert_equal 0, tasks(:centeio).days_late, "put off on purpose: a past due date is not late"
    assert_equal 1, counts[:mine_due_7d], "TASK-0901, due the 18th; TASK-0905 is parked"
    assert_equal Task.active.mine.count - 1, counts[:mine_open], "TASK-0905 waits in Depois"
  end

  test "gives Início three of them, and only their queries" do
    queries = queries_in { @numbers = Counts.new.slice(*Cockpit::NUMBERS) }

    assert_equal Cockpit.new.numbers, @numbers
    assert_operator queries, :<, Counts.new.to_h.size, "the page does not pay for the eleven it does not show"
  end
end
