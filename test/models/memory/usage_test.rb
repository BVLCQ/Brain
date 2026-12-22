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

  test "records the decider's call with the tokens the wire gave and the price taken with it" do
    verdict = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "mesma vistoria", provider: "openai",
      model: "gpt-6-luna", input_tokens: 950, output_tokens: 40)
    price = Hindsight::Prices.for("gpt-6-luna")

    Memory::Usage.record_decider_call(verdict, price:, at: Time.new(2026, 12, 21, 23, 30, 0, "-03:00"))

    row = Memory::Usage.sole
    assert_equal [ Date.new(2026, 12, 21), "decider", "decider", "same_task" ], [ row.day, row.source, row.kind, row.operation ]
    assert_equal [ "gpt-6-luna", 1, 950, 40, "tokens" ], [ row.model, row.calls, row.input_tokens, row.output_tokens, row.recorded ]
    assert_equal BigDecimal("0.1"), row.price_input
    assert_equal "https://developers.openai.com/api/docs/pricing", row.price_source
    assert_nil row.fold_key, "a call is not a fold's leaf"
    assert_equal "https://developers.openai.com/api/docs/pricing", row.snapshot_price.source
  end

  test "records a call the wire gave no tokens for as a call only, and a failed one the same" do
    verdict = Brain::Extensions::MemoryProvider::Verdict.new(answer: "no", reason: nil, provider: "hindsight", model: "hs-decide-1-flash")

    Memory::Usage.record_decider_call(verdict, price: Hindsight::Prices.for("hs-decide-1-flash"), at: Time.new(2026, 12, 21, 10, 0, 0, "-03:00"))
    Memory::Usage.record_decider_failure(model: "hs-decide-1-flash", price: nil, at: Time.new(2026, 12, 21, 11, 0, 0, "-03:00"))

    assert_equal [ "calls", "calls" ], Memory::Usage.order(:id).pluck(:recorded)
    assert_equal [ 0, 0 ], Memory::Usage.order(:id).pluck(:input_tokens)
    assert Memory::Usage.order(:id).first.price_input.present?, "the verdict's call keeps its catalog snapshot"
    assert_nil Memory::Usage.order(:id).second.price_input, "a failed call with no price known stays unpriced, never zero"
  end

  test "records a one-sided verdict as a call only, with the missing side never read as a counted zero" do
    price = Hindsight::Prices.for("gpt-6-luna")
    one_sided = ->(input, output) { Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: nil,
      provider: "openai", model: "gpt-6-luna", input_tokens: input, output_tokens: output) }

    Memory::Usage.record_decider_call(one_sided.(950, nil), price:, at: Time.new(2026, 12, 21, 10, 0, 0, "-03:00"))
    Memory::Usage.record_decider_call(one_sided.(nil, 40), price:, at: Time.new(2026, 12, 21, 10, 1, 0, "-03:00"))

    assert_equal [ "calls", "calls" ], Memory::Usage.order(:id).pluck(:recorded),
      "a verdict that vouched for one side only vouched for nothing: the row counts a call, unestimated"
    assert_equal [ nil, nil ], Memory::Usage.order(:id).map { it.to_line.cost }, "the meter never prices the missing side as zero"
  end

  test "writes the fold's day once, whatever runs again, and prices nothing it did not read" do
    usage = Brain::Extensions::MemoryProvider::Usage
    lines = [
      usage.new(kind: "llm", operation: "retain", model: "claude-haiku-5-5", requests: 3, input_tokens: 3_000, output_tokens: 1_500,
        price: Hindsight::Prices.for("claude-haiku-5-5")),
      usage.new(kind: "embedding", operation: nil, model: "text-embedding-bge-m3", requests: 1, input_tokens: 5_000, output_tokens: 0,
        price: Brain::Extensions::MemoryProvider::Price.local)
    ]

    Memory::Usage.record_server_day(Date.new(2026, 12, 20), lines, at: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))
    Memory::Usage.record_server_day(Date.new(2026, 12, 20), lines, at: Time.new(2026, 12, 21, 6, 0, 0, "-03:00"))

    assert_equal 2, Memory::Usage.count, "the second run of the day changed nothing"
    rows = Memory::Usage.order(:kind)
    assert_equal [ "2026-12-20", "llm", "retain" ], [ rows.second.day.to_s, rows.second.kind, rows.second.operation ]
    assert_equal [ 3, 3_000, 1_500, "tokens" ], [ rows.second.calls, rows.second.input_tokens, rows.second.output_tokens, rows.second.recorded ]
    assert rows.second.fold_key.present?
    assert_equal BigDecimal(0), rows.first.price_input, "the local embeddings cost nothing, priced local as read"
    assert_nil rows.first.price_source, "local is not a page's price"
  end

  test "keeps the day written once when two folds race past the exists? check" do
    usage = Brain::Extensions::MemoryProvider::Usage
    lines = [ usage.new(kind: "llm", operation: "retain", model: "claude-haiku-5-5", requests: 3, input_tokens: 3_000,
      output_tokens: 1_500, price: Hindsight::Prices.for("claude-haiku-5-5")) ]

    Memory::Usage.record_server_day(Date.new(2026, 12, 20), lines)
    with_the_exists_check_blinded do
      Memory::Usage.record_server_day(Date.new(2026, 12, 20), lines)
    end

    assert_equal 1, Memory::Usage.count, "the loser's insert bounced off the index; the winner stands whole"
    row = Memory::Usage.sole
    assert_equal [ 3, 3_000, 1_500 ], [ row.calls, row.input_tokens, row.output_tokens ], "nothing doubled or halved"
  end

  test "answers the month's lines merged by snapshot, the same leaf at two of them as two lines" do
    december = Time.new(2026, 12, 1, 0, 0, 0, "-03:00")...Time.new(2027, 1, 1, 0, 0, 0, "-03:00")
    Memory::Usage.create!(day: Date.new(2026, 12, 14), source: "server", kind: "llm", operation: "retain", model: "claude-haiku-5-5",
      calls: 4, input_tokens: 4_000, output_tokens: 2_000, recorded: "tokens", price_input: 0.1, price_output: 0.5,
      price_source: "https://platform.claude.com/docs/en/about-claude/pricing", price_measured_on: Date.new(2026, 12, 14))
    Memory::Usage.create!(day: Date.new(2026, 12, 18), source: "server", kind: "llm", operation: "retain", model: "claude-haiku-5-5",
      calls: 6, input_tokens: 6_000, output_tokens: 3_000, recorded: "tokens", price_input: 0.12, price_output: 0.6,
      price_source: "https://platform.claude.com/docs/en/about-claude/pricing", price_measured_on: Date.new(2026, 12, 18))
    Memory::Usage.create!(day: Date.new(2026, 12, 20), source: "decider", kind: "decider", operation: "same_task", model: "gpt-6-luna",
      calls: 1, input_tokens: 950, recorded: "tokens")
    Memory::Usage.create!(day: Date.new(2026, 11, 30), source: "server", kind: "llm", operation: "retain", model: "claude-haiku-5-5",
      calls: 9, recorded: "tokens")
    Memory::Usage.create!(day: Date.new(2027, 1, 2), source: "server", kind: "llm", operation: "retain", model: "claude-haiku-5-5",
      calls: 7, recorded: "tokens")

    lines = Memory::Usage.monthly_lines(december)

    assert_equal 3, lines.size, "the same leaf at two snapshots reads as two lines, each with its own; November and January stay out of December"
    first, second = lines.select { it.operation == "retain" }.sort_by { it.price.measured_on }
    assert_equal [ 4, 4_000, 2_000 ], [ first.requests, first.input_tokens, first.output_tokens ]
    assert_equal Date.new(2026, 12, 14), first.price.measured_on
    assert_equal [ 6, 6_000, 3_000 ], [ second.requests, second.input_tokens, second.output_tokens ]
    assert_equal BigDecimal("0.12"), second.price.input, "each line carries the snapshot it was priced at, never the first's"
    decider = lines.find { it.kind == "decider" }
    assert_equal [ "same_task", "gpt-6-luna", 1, 950 ], [ decider.operation, decider.model, decider.requests, decider.input_tokens ]
    assert_nil decider.price, "a row priced nothing is answered priced nothing, never local by accident"
  end

private

  # The fold race: the second run's exists? check comes back before the first's row is visible to it, so the
  # check passes and the insert is reached — and the unique partial index, not the check, is what keeps the
  # leaf single and the first row's counts standing.
  def with_the_exists_check_blinded
    Memory::Usage.singleton_class.alias_method :exists_seen, :exists?
    Memory::Usage.define_singleton_method(:exists?) { |*| false }
    yield
  ensure
    Memory::Usage.singleton_class.alias_method :exists?, :exists_seen
  end
end
