require "test_helper"

# The usage record's own invariants (P5-09b): what a row is of, what it counts, and the price snapshot that
# keeps a past day's cost readable after the catalog moves — never guessed at.
class Memory::UsageTest < ActiveSupport::TestCase
  test "records a decider call with its day, its tokens and the price snapshot taken with it" do
    Memory::Usage.create!(day: Date.new(2026, 12, 21), source: "decider", kind: "decider", operation: "same_task",
      model: "gpt-6-luna", calls: 1, input_tokens: 950, output_tokens: 40, recorded: "tokens",
      price_input: 0.1, price_output: 0.5, price_source: "https://developers.openai.com/api/docs/pricing",
      price_measured_on: Date.new(2026, 12, 21))

    row = Memory::Usage.sole
    assert_equal [ "decider", "decider", "same_task" ], [ row.source, row.kind, row.operation ]
    assert_equal [ 1, 950, 40, "tokens" ], [ row.calls, row.input_tokens, row.output_tokens, row.recorded ]
    assert_nil row.fold_key, "the decider's rows are per call, not a fold's leaf"
    assert_equal BigDecimal("0.1"), row.price_input
    assert_equal Date.new(2026, 12, 21), row.price_measured_on
    assert_equal "https://developers.openai.com/api/docs/pricing", row.price_source
    assert_equal "memory_usages", Memory::Usage.table_name
  end

  test "records a server fold's leaf with the key that keeps the day idempotent" do
    key = JSON.generate([ "2026-12-20", "llm", "retain", "claude-haiku-5-5" ])
    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "llm", operation: "retain",
      model: "claude-haiku-5-5", calls: 10, input_tokens: 10_000, output_tokens: 5_000, recorded: "tokens",
      fold_key: key, price_input: 0.1, price_output: 0.5, price_source: "https://platform.claude.com/docs/en/about-claude/pricing",
      price_measured_on: Date.new(2026, 12, 21))

    assert Memory::Usage.sole.fold_key.present?
  end

  test "keeps two server folds of the same day, kind, operation and model out, and decider rows apart" do
    key = JSON.generate([ "2026-12-20", "llm", "retain", "claude-haiku-5-5" ])
    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "llm", operation: "retain",
      model: "claude-haiku-5-5", calls: 10, input_tokens: 10_000, output_tokens: 5_000, recorded: "tokens", fold_key: key)

    error = assert_raises(ActiveRecord::RecordNotUnique) do
      Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "llm", operation: "retain",
        model: "claude-haiku-5-5", calls: 3, recorded: "tokens", fold_key: key)
    end
    assert_match(/fold_key|UNIQUE/i, error.message)

    # Two calls to the same decider on the same day are two rows: their keys are nil, and nulls stay distinct.
    2.times do
      Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "decider", kind: "decider", operation: "same_task",
        model: "gpt-6-luna", recorded: "tokens", input_tokens: 1, price_input: 0.1)
    end
    assert_equal 3, Memory::Usage.count
  end

  test "keeps a fold of a day with no operation apart from one that names it" do
    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "embedding", operation: nil,
      model: "modelo-novo", calls: 1, recorded: "tokens", fold_key: JSON.generate([ "2026-12-20", "embedding", nil, "modelo-novo" ]))
    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "embedding", operation: "retain",
      model: "modelo-novo", calls: 1, recorded: "tokens", fold_key: JSON.generate([ "2026-12-20", "embedding", "retain", "modelo-novo" ]))

    assert_equal 2, Memory::Usage.count, "a nil operation is its own leaf, not the same as any named one"
  end

  test "refuses a row that does not say what it is of, or counts less than one call" do
    row = Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "llm", recorded: "tokens")

    assert_not row.valid?
    assert_equal [ "não pode ficar em branco" ], row.errors.messages[:model]

    assert_not Memory::Usage.new(day: Date.new(2026, 12, 20), source: "mirror", kind: "llm", model: "m", recorded: "tokens").valid?,
      "the source is the decider's call or the server's fold, nothing else"
    assert_not Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "llm", model: "m", recorded: "estimates").valid?
    assert_not Memory::Usage.new(source: "server", kind: "llm", model: "m", recorded: "tokens").valid?, "a row without its day is not a reading"
    assert_not Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "llm", model: "m", recorded: "tokens", calls: 0).valid?,
      "a row stands for at least one call"
    assert_not Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "llm", model: "m", recorded: "tokens", input_tokens: -1).valid?
    assert_not Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "vector", model: "m", recorded: "tokens").valid?,
      "the kind is one the meter orders, nothing else"
    assert_empty Memory::Usage.all
  end

  test "refuses a price snapshot below zero, so a typo'd catalog never prices a day negative" do
    row = Memory::Usage.new(day: Date.new(2026, 12, 20), source: "server", kind: "llm", model: "claude-haiku-5-5",
      recorded: "tokens", price_input: -1)

    assert_not row.valid?
    assert_equal [ "precisa ser maior ou igual a 0" ], row.errors.messages[:price_input]
    assert_empty Memory::Usage.all
  end

  test "reads nothing from an empty ledger, and answers the month's rows of a populated one" do
    assert_empty Memory::Usage.where(day: Date.new(2026, 12, 1)..Date.new(2026, 12, 31))

    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "server", kind: "llm", operation: "retain",
      model: "claude-haiku-5-5", calls: 10, input_tokens: 10_000, output_tokens: 5_000, recorded: "tokens")
    Memory::Usage.create!(day: Date.new(2026, 11, 30), source: "server", kind: "llm", operation: "retain",
      model: "claude-haiku-5-5", calls: 1, recorded: "tokens")

    assert_equal 1, Memory::Usage.where(day: Date.new(2026, 12, 1)..Date.new(2026, 12, 31)).count
    assert_equal 1, Memory::Usage.where(day: Date.new(2026, 11, 1)..Date.new(2026, 11, 30)).count
  end
end
