require "test_helper"

class CodesTest < ActiveSupport::TestCase
  # test_brain.py::IdsTests::test_normalize_translates_legacy_and_keeps_new, ids.normalize.
  test "parses every legacy form to the current one" do
    {
      "A-0146" => "TASK-0146", "D-0001" => "DEC-0001", "E-0002" => "WIN-0002", "R-0003" => "PROP-0003",
      "M-0004" => "MSG-0004", "S-0005" => "PUB-0005", "F-0006" => "FOCUS-0006",
      "G1" => "GOAL-1", "P3" => "PROJ-3", "P3.2" => "PROJ-3.2"
    }.each { |legacy, current| assert_equal current, Codes.parse(legacy), legacy }
  end

  test "keeps every current form" do
    %w[ TASK-0146 DEC-0001 WIN-0002 PROP-0003 MSG-0004 PUB-0005 FOCUS-0006 PROC-0007 OPP-0008 ASK-0009 FB-0010
        SRC-0011 GOAL-1 GOAL-12 PROJ-3 PROJ-3.2 PROJ-10.11 ].each { |code| assert_equal code, Codes.parse(code), code }
  end

  test "accepts lower case and other paddings" do
    {
      "a-146" => "TASK-0146", "a-00146" => "TASK-0146", "task-7" => "TASK-0007", "Dec-12" => "DEC-0012",
      "f-1" => "FOCUS-0001", "fb-1" => "FB-0001", "g01" => "GOAL-1", "Goal-007" => "GOAL-7", "p3.2" => "PROJ-3.2",
      "PROJ-03.02" => "PROJ-3.2", "proj-3" => "PROJ-3"
    }.each { |input, current| assert_equal current, Codes.parse(input), input }
  end

  test "pads long codes to four digits and lets them grow" do
    assert_equal "TASK-0001", Codes.parse("A-1")
    assert_equal "TASK-9999", Codes.parse("A-9999")
    assert_equal "TASK-10000", Codes.parse("A-10000")
    assert_equal "TASK-123456", Codes.parse("TASK-123456")
  end

  test "strips surrounding whitespace, unicode separators included" do
    [ " A-0146 ", "\tA-0146\n", "\u2028A-0146\u2029", "\u0085A-0146\u00a0" ].each do |input|
      assert_equal "TASK-0146", Codes.parse(input), input.inspect
    end
  end

  test "answers nil for anything that is not a code" do
    [ nil, "", "   ", 146, "eu", "marina-demo", "operacoes", "TASK", "TASK-", "TASK-12a", "X-0001", "B-0001", "G",
      "P", "G-1", "P3.2.1", "PROJ-3.", "GOAL-1.2", "TASK-0146.1", "A-0146 TASK-0147", "A-0146\nTASK-0147",
      "TASK-\u0661\u0662", "TASK-\uff10\uff11", "https://example.com/TASK-0146" ].each do |input|
      assert_nil Codes.parse(input), input.inspect
    end
  end

  test "makes codes with the prefix's width" do
    assert_equal "TASK-0146", Codes.make("TASK", 146)
    assert_equal "SRC-0001", Codes.make("SRC", 1)
    assert_equal "TASK-10000", Codes.make("TASK", 10_000)
    assert_equal "GOAL-1", Codes.make("GOAL", 1)
    assert_equal "PROJ-3", Codes.make("PROJ", 3)
    assert_equal "PROJ-3.2", Codes.make("PROJ-3", 2)
  end

  test "refuses to make a code for an unknown sequence" do
    [ "A", "TASKS", "PROJ-3.2", "GOAL-1", "" ].each do |sequence|
      assert_raises(ArgumentError, sequence) { Codes.make(sequence, 1) }
    end
  end

  test "splits a code into its sequence and number" do
    assert_equal [ "TASK", 146 ], Codes.split("TASK-0146")
    assert_equal [ "TASK", 146 ], Codes.split("A-0146")
    assert_equal [ "GOAL", 1 ], Codes.split("G1")
    assert_equal [ "PROJ", 3 ], Codes.split("PROJ-3")
    assert_equal [ "PROJ-3", 2 ], Codes.split("P3.2")
    assert_nil Codes.split("marina-demo")
  end

  test "matches the current and legacy forms of a prefix for routes" do
    assert_match pattern("TASK"), "TASK-0146"
    assert_match pattern("TASK"), "A-0146"
    assert_match pattern("TASK"), "a-146"
    assert_match pattern("PROJ"), "PROJ-3.2"
    assert_match pattern("PROJ"), "P3"
    assert_match pattern("GOAL"), "G1"
    assert_no_match pattern("TASK"), "GOAL-1"
    assert_no_match pattern("TASK"), "D-0001"
    assert_no_match pattern("GOAL"), "marina-demo"
  end

  test "takes the prefixes extensions register, only while they are registered" do
    assert_nil Codes.parse("BATCH-0001")

    with_registered_prefix("BATCH") do
      assert_equal "BATCH-0001", Codes.parse("batch-1")
      assert_equal [ "BATCH", 12 ], Codes.split("BATCH-0012")
      assert_equal "BATCH-0012", Codes.make("BATCH", 12)
      assert Codes.sequence?("BATCH")
      assert_equal "TASK-0146", Codes.parse("A-0146")
      assert_match pattern("BATCH"), "BATCH-0012"
    end

    assert_nil Codes.parse("BATCH-0001")
    assert_not Codes.sequence?("BATCH")
  end

  private
    def with_registered_prefix(prefix)
      official, Brain::Extensions.registry = Brain::Extensions.registry, Brain::Extensions::Registry.new
      manifest = Brain::Extensions::Manifest.parse("name" => "batches", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "records" => [ "batch" ])
      Brain::Extensions::Points.new(Brain::Extensions.registry, Brain::Extensions.registry.add(manifest))
        .record_type :batch, model: "Batches::Batch", prefix: prefix
      yield
    ensure
      Brain::Extensions.registry = official
    end

    def pattern(prefix)
      /\A#{Codes.pattern(prefix)}\z/
    end
end
