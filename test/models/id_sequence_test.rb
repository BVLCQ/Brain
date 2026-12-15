require "test_helper"

class IdSequenceTest < ActiveSupport::TestCase
  test "numbers each prefix on its own, from one" do
    assert_equal "TASK-0001", IdSequence.next_code("TASK")
    assert_equal "TASK-0002", IdSequence.next_code("TASK")
    assert_equal "DEC-0001", IdSequence.next_code("DEC")
    assert_equal "GOAL-1", IdSequence.next_code("GOAL")
  end

  test "keeps one row per prefix" do
    3.times { IdSequence.next_code("TASK") }
    IdSequence.next_code("DEC")

    assert_equal({ "DEC" => 1, "TASK" => 3 }, IdSequence.where(prefix: %w[ DEC TASK ]).order(:prefix).pluck(:prefix, :last_number).to_h)
  end

  test "numbers deliverables inside their project" do
    assert_equal "PROJ-3.1", IdSequence.next_code("PROJ-3")
    assert_equal "PROJ-3.2", IdSequence.next_code("PROJ-3")
    assert_equal "PROJ-4.1", IdSequence.next_code("PROJ-4")
  end

  test "refuses an unknown sequence and writes nothing" do
    assert_no_difference -> { IdSequence.count } do
      [ "A", "TASKS", "PROJ-3.2", "" ].each do |sequence|
        assert_raises(ArgumentError, sequence) { IdSequence.next_code(sequence) }
      end
    end
  end

  test "gives the number back when the creating transaction rolls back" do
    IdSequence.next_code("TASK")
    IdSequence.transaction do
      assert_equal "TASK-0002", IdSequence.next_code("TASK")
      raise ActiveRecord::Rollback
    end

    assert_equal "TASK-0002", IdSequence.next_code("TASK")
  end

  test "continues after a claimed code and never goes back" do
    IdSequence.claim("A-0146")
    assert_equal "TASK-0147", IdSequence.next_code("TASK")

    IdSequence.claim("TASK-0010")
    assert_equal "TASK-0148", IdSequence.next_code("TASK")

    IdSequence.claim("P3.7")
    assert_equal "PROJ-3.8", IdSequence.next_code("PROJ-3")
  end

  test "refuses to claim something that is not a code" do
    assert_raises(ArgumentError) { IdSequence.claim("marina-demo") }
  end
end
