require "test_helper"

# A row is a pair judged different; the pairs not judged yet are scored on demand for the review queue (Brain 2's
# dupes.pairs and `action dupes`).
class DuplicatePairTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "needs a reason, another task, and one judgement per pair and direction" do
    pair = duplicate_pairs(:encomenda_not_orcamento)

    assert_not DuplicatePair.new(task: tasks(:forno), other: tasks(:das), reason: " ").valid?
    assert_not DuplicatePair.new(task: tasks(:forno), other: tasks(:forno), reason: "x").valid?
    assert_not DuplicatePair.new(task: pair.task, other: pair.other, reason: "de novo").valid?
    assert DuplicatePair.new(task: pair.other, other: pair.task, reason: "do outro lado").valid?
  end

  test "refuses a pair of a task with itself in the database too" do
    assert_raises(ActiveRecord::StatementInvalid) do
      DuplicatePair.new(task: tasks(:forno), other: tasks(:forno), reason: "x").save!(validate: false)
    end
  end

  test "finds nothing to judge among the bakery's tasks" do
    assert_empty DuplicatePair.unjudged
  end

  # test_scan_not_dup_and_merge_through_proposal: pairs of open tasks from 0.3, best first, never a judged one.
  test "scores the open pairs not judged yet, best first" do
    acting_as(:owner) do
      Task.open(title: "Limpar o forno a lenha")
      Task.open(title: "Instalar o forno novo")
    end

    pairs = DuplicatePair.unjudged
    codes = pairs.map { [ it.task.code, it.other.code ] }

    assert pairs.none?(&:persisted?)
    assert_equal [ %w[ TASK-0001 TASK-0901 ], %w[ TASK-0002 TASK-0902 ] ], codes & [ %w[ TASK-0001 TASK-0901 ], %w[ TASK-0002 TASK-0902 ] ]
    assert_equal pairs.sort_by { [ -it.score, it.task.code, it.other.code ] }, pairs
    assert pairs.all? { it.score >= Task::Similarity::CANDIDATE }
    assert_equal [ "título: forno, lenha" ], pairs.find { it.task.code == "TASK-0001" && it.other.code == "TASK-0901" }.why
    assert_not_includes codes, %w[ TASK-0902 TASK-0903 ]
  end

  test "leaves out the pairs judged either way round, and closed tasks" do
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    assert_includes DuplicatePair.unjudged.map { it.task.code }, "TASK-0001"

    acting_as(:owner) { tasks(:forno).not_duplicate("TASK-0001", reason: "limpar não é conferir") }
    assert_empty DuplicatePair.unjudged

    acting_as(:owner) { tasks(:forno).retract_not_duplicate("TASK-0001") }
    acting_as(:owner) { tasks(:forno).close(how: "conferido") }
    assert_empty DuplicatePair.unjudged
  end

  test "keeps the threshold it is given" do
    assert_equal [ %w[ TASK-0901 TASK-0904 ], %w[ TASK-0901 TASK-0902 ] ],
      DuplicatePair.unjudged(threshold: 0.14).map { [ it.task.code, it.other.code ] }
  end
end
