require "test_helper"

# The monthly cost meter (P5-09; P5-09b; H-01, spec/05 §7; Brain 2's cost-meter cases): the calendar month in the
# machine's zone, by operation, the decider included, every dollar the model's own (recorded usage × the measured
# price). The usage is Brain's own record first — the folded days and the decider's calls, each with its price
# snapshot — and the server's trace only for the days after the newest folded one; a row without a price says
# "custo não estimado", and a state never shows a number in place of one it could not read.
class Memory::CostMeterTest < ActiveSupport::TestCase
  include MachineZone

  MemoryProvider = Brain::Extensions::MemoryProvider
  Price = MemoryProvider::Price

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    # The fold's swept-since mark is a cache entry; the test store is Null, so the tests hold their own.
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rails.cache = @original_cache
  end

  test "reads nothing when memory is off, and says zero without asking the server" do
    travel_to Time.utc(2026, 12, 14, 15)
    MemorySetup.current.update!(mode: "none")

    meter = Memory::CostMeter.new

    assert_equal "off", meter.state
    assert_equal [ 0, true, 0, [], nil ], [ meter.total, meter.complete?, meter.calls, meter.rows, meter.retention_days ]
    assert_equal "dezembro de 2026", meter.month_label
    assert_equal "A memória está desligada neste mês: nada roda e nada custa.", meter.note
    assert_not_requested :get, %r{/llm-requests}
  end

  test "reads zero as a certainty when nothing that runs can cost and the server does not answer" do
    MemorySetup.current.update!(mode: "embed")
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    meter = Memory::CostMeter.new

    assert_equal "local", meter.state
    assert_equal [ 0, true ], [ meter.total, meter.complete? ]
    assert_equal "Tudo o que a memória usa roda nesta máquina: o custo fica em zero.", meter.note
  end

  test "measures the month by operation and model, the decider included, every cost computed from tokens and price" do
    MemorySetup.current.update!(providers: { "llm" => "anthropic", "decider" => "openai" })
    record retain: 10, reflect: 2
    @fake.record_llm_requests("brain", [ call(operation: "retain", scope: "embedding_document", model: "text-embedding-bge-m3",
      started_at: "2026-12-14T10:00:00+00:00", input: 48_000, output: 0) ])
    folded_day Date.new(2026, 12, 15), source: "decider", model: "hs-decide-1-flash", calls: 3, price: Price.local
    folded_day Date.new(2026, 12, 16), source: "decider", model: "gpt-6-luna", calls: 2, recorded: "calls"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal "measured", meter.state
    assert_equal %w[ llm llm embedding decider decider ], meter.rows.map(&:kind)
    assert_equal [ "reflect", "retain", "retain", "same_task", "same_task" ], meter.rows.map(&:operation)
    assert_equal [ "gpt-6-luna", "hs-decide-1-flash" ], meter.rows.last(2).map(&:model)
    assert_equal [ 2, 10, 1, 2, 3 ], meter.rows.map(&:requests)
    assert_equal [ 8_000, 10_000, 48_000, 0, 0 ], meter.rows.map(&:input_tokens)
    assert_equal [ 4_000, 5_000, 0, 0, 0 ], meter.rows.map(&:output_tokens)
    # At Haiku's measured price: 10.000 in at 0,10 and 5.000 out at 0,50 by the million; reflect's 8.000 and 4.000.
    assert_equal BigDecimal("0.0035"), meter.rows.second.cost
    assert_equal BigDecimal("0.0028"), meter.rows.first.cost
    assert_equal BigDecimal(0), meter.rows.third.cost, "the local embeddings cost nothing"
    assert_nil meter.rows.fourth.cost, "a hosted decider's calls with no tokens are not estimated"
    assert_equal "calls", meter.rows.fourth.recorded
    assert_equal "gpt-6-luna", meter.rows.fourth.model
    assert_equal BigDecimal(0), meter.rows.fifth.cost, "the local decider's calls cost nothing"
    assert_equal "hs-decide-1-flash", meter.rows.fifth.model
    assert_equal BigDecimal("0.0063"), meter.total
    assert_equal 18, meter.calls
    assert_not meter.complete?
    assert_equal "Custo não estimado em 1 linha, sem preço medido: o total não é o custo inteiro do mês.", meter.note
    assert_equal({ "month" => "2026-12", "mode" => "full", "state" => "measured", "currency" => "USD", "total" => "0.0063",
      "complete" => false, "calls" => 18, "retention_days" => nil, "covered_since" => nil, "note" => meter.note }, meter.as_json.except("rows"))
    assert_equal 5, meter.as_json["rows"].size
    assert_equal({ "kind" => "llm", "operation" => "reflect", "model" => "claude-haiku-5-5", "calls" => 2, "input_tokens" => 8_000,
      "output_tokens" => 4_000, "recorded" => "tokens", "local" => false, "cost" => "0.0028", "price" => {
        "input" => "0.1", "output" => "0.5", "request" => nil, "source" => "https://platform.claude.com/docs/en/about-claude/pricing", "measured_on" => "2026-12-21" } },
      meter.as_json.fetch("rows").first)
  end

  test "is complete when every row is priced and the reading reaches the month's first day" do
    record retain: 10
    folded_day Date.new(2026, 12, 15), source: "decider", model: "hs-decide-1-flash", calls: 3, price: Price.local

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert meter.complete?
    assert_not meter.truncated?
    assert_equal "O custo do mês até agora, pelo que o servidor registrou e pelos preços medidos de cada provedor.", meter.note
    assert_equal "0.0035", meter.as_json["total"]
  end

  test "reads the table first, and asks the server only for the days after the newest folded one" do
    MemorySetup.current.update!(providers: { "llm" => "anthropic", "decider" => "openai" })
    folded_day Date.new(2026, 12, 14), operation: "retain", model: "claude-haiku-5-5", calls: 1, input: 999, output: 999,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    folded_day Date.new(2026, 12, 18), operation: "retain", model: "claude-haiku-5-5", calls: 4, input: 4_000, output: 2_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    folded_day Date.new(2026, 12, 20), operation: "retain", model: "claude-haiku-5-5", calls: 1, input: 6_000, output: 3_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    Memory::UsageFold.mark_swept(Date.new(2026, 11, 19))
    @fake.record_llm_requests("brain", [
      call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-21T09:00:00+00:00", input: 100, output: 100)
    ])

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    # The fold already holds the 20th: the server is asked from the 21st's midnight in the machine's zone, and
    # for nothing earlier — the folded days are the table's, not the trace's.
    assert_requested :get, %r{/banks/brain/llm-requests\?} do |request|
      URI.decode_www_form(request.uri.query).to_h.slice("start_date", "end_date") ==
        { "start_date" => "2026-12-21T00:00:00-03:00", "end_date" => "2027-01-01T00:00:00-03:00" }
    end
    assert_not_requested :get, %r{/banks/brain/llm-requests\?} do |request|
      URI.decode_www_form(request.uri.query).to_h["start_date"] < "2026-12-21"
    end
    assert_equal [ "llm/retain" ], meter.rows.map { "#{it.kind}/#{it.operation}" }
    assert_equal [ 7, 11_099, 6_099 ], [ meter.rows.sole.requests, meter.rows.sole.input_tokens, meter.rows.sole.output_tokens ]
    assert_equal BigDecimal("0.0041594"), meter.rows.sole.cost
    assert meter.complete?, "the fold's sweep proves the quiet days, so the month reads whole"
  end

  test "says where a quiet early month reaches when the fold has not swept past it yet" do
    folded_day Date.new(2026, 12, 20), operation: "retain", model: "claude-haiku-5-5", calls: 4, input: 4_000, output: 2_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    # Without the fold's proof, the days before the oldest row could have been lost: the reading says where it
    # can prove it, and it is not complete.
    assert_equal Date.new(2026, 12, 20), meter.covered_since
    assert_not meter.complete?

    Memory::UsageFold.mark_swept(Date.new(2026, 12, 1))

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_nil meter.covered_since, "the fold swept the quiet first days, so the reading reaches the month's start"
    assert meter.complete?
  end

  test "still measures from the table when the server does not answer, and says the reading is not complete" do
    folded_day Date.new(2026, 12, 20), operation: "retain", model: "claude-haiku-5-5", calls: 4, input: 4_000, output: 2_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal "measured", meter.state
    assert_equal BigDecimal("0.0014"), meter.total, "the table answered, so the folded part is a reading"
    assert_not meter.complete?, "the days after the fold were not read"
    assert_nil meter.retention_days
    assert_equal Date.new(2026, 12, 20), meter.covered_since, "the table alone reaches back only to its oldest day"

    # Even with the fold's proof reaching past the month's start, the trace of the days after the fold was
    # never read: the reading is not complete.
    Memory::UsageFold.mark_swept(Date.new(2026, 12, 1))

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_nil meter.covered_since
    assert_not meter.complete?, "a server that did not answer leaves the reading short, however much the table proved"
  end

  test "says the reading is partial when the fold is behind the server's short window" do
    folded_day Date.new(2026, 12, 18), operation: "retain", model: "claude-haiku-5-5", calls: 4, input: 4_000, output: 2_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    @fake.record_llm_requests("brain", [])
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 21, 12, 0, 0, "-03:00")

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    # The trace covers the 20th on; the 19th is in neither the table nor the trace: the reading says where it
    # reaches, and it is not complete.
    assert_equal Date.new(2026, 12, 20), meter.covered_since
    assert_not meter.complete?
  end

  # apps/brain #37: the fold is one night behind under the one-day default, and the mark and the table prove the early
  # month. The live window begins at the missed day's midnight, the server's line falls inside it at noon, and the
  # answer holds that day's calls from noon on only: the reading says it begins on that day, whatever the table
  # proved, and is not complete.
  test "says where the reading begins when the server's retention cuts the live window, whatever the table proved" do
    folded_day Date.new(2026, 12, 19), operation: "retain", model: "claude-haiku-5-5", calls: 4, input: 4_000, output: 2_000,
      price: Hindsight::Prices.for("claude-haiku-5-5")
    Memory::UsageFold.mark_swept(Date.new(2026, 12, 1))
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T13:30:00+00:00", input: 999, output: 999),
      call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T16:00:00+00:00", input: 100, output: 50)
    ])

    meter = Memory::CostMeter.new(now: @fake.now)

    assert_equal [ 5, 4_100, 2_050 ], [ meter.calls, meter.rows.sole.input_tokens, meter.rows.sole.output_tokens ],
      "the folded day and the call the server still holds of the missed one; its morning is gone"
    assert_equal Date.new(2026, 12, 20), meter.covered_since, "the reading begins where the line fell, though the mark and the table reach the month's start"
    assert_not meter.complete?
  end

  test "prices the hosted decider's recorded calls, and never reads a cost out of an unknown one" do
    MemorySetup.current.update!(providers: { "llm" => "anthropic", "decider" => "openai" })
    folded_day Date.new(2026, 12, 20), source: "decider", model: "hs-decide-1-flash", calls: 2, input: 19_000, output: 800,
      price: Hindsight::Prices.for("hs-decide-1-flash")
    folded_day Date.new(2026, 12, 20), source: "decider", model: "modelo-desconhecido", calls: 1, input: 100, recorded: "calls"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal BigDecimal("0.00038"), meter.rows.first.cost, "19.000 tokens in at 0,02 by the million, output free"
    assert_nil meter.rows.second.cost, "a model with no price stays unestimated, never zero"
    assert_equal "0.0004", meter.as_json["total"]
    assert_not meter.complete?
    assert_equal "Custo não estimado em 1 linha, sem preço medido: o total não é o custo inteiro do mês.", meter.note
  end

  test "counts the decider's recorded calls of the month, and leaves the egress register to its audit" do
    MemorySetup.current.update!(providers: { "llm" => "anthropic", "decider" => "local" })
    folded_day Date.new(2026, 12, 15), source: "decider", model: "hs-decide-1-flash", calls: 2, price: Price.local
    folded_day Date.new(2026, 11, 30), source: "decider", model: "hs-decide-1-flash", calls: 1, price: Price.local
    decider_calls 4, place: "remote", at: "2026-12-16T10:00:00+00:00"
    EgressEntry.create!(purpose: "memory.server", host: "127.0.0.1", classification: "local", allowed: true, bytes_out: 10,
      payload_class: "none", created_at: "2026-12-16T10:00:00+00:00")

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal [ "local" ], meter.rows.map { it.price.local? ? "local" : "hosted" }
    assert_equal [ 2 ], meter.rows.map(&:requests), "the month's recorded calls, not the register's"
    assert_equal "hs-decide-1-flash", meter.rows.sole.model
    assert_equal "decisão", I18n.t(meter.rows.sole.operation, scope: "settings.memory.cost.operations")
  end

  test "says the month was empty, and reads nothing into it" do
    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal "measured", meter.state
    assert_equal [ 0, [], true ], [ meter.total, meter.rows, meter.complete? ]
    assert_equal "Nenhuma chamada registrada neste mês.", meter.note
    assert_equal "0.0", meter.as_json["total"]
  end

  test "says the reading is partial when it stopped at its cap, and when the server keeps less than the month" do
    record retain: 10
    @fake.retention_days = 5
    @fake.now = Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
    truncated = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"),
      provider: provider_answering(usage: MemoryProvider::UsageLog.new(rows: [], retention_days: 35, complete: false)))

    assert truncated.truncated?
    assert_not truncated.complete?

    short = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal Date.new(2026, 12, 16), short.covered_since
    assert_not short.complete?, "the server's record reaches back only five days"
    assert_nil Memory::CostMeter.new(now: Time.new(2026, 12, 3, 12, 0, 0, "-03:00")).covered_since, "the month is younger than the record"
  end

  test "reads no number when the server does not answer and something can cost" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal "unavailable", meter.state
    assert_equal [ nil, false, [] ], [ meter.total, meter.complete?, meter.rows ]
    assert_equal "O servidor de memória não respondeu: o custo do mês não foi lido.", meter.note
  end

  test "reads a provider that records no usage as unsupported, with no number" do
    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"), provider: provider_answering(with_usage: false))

    assert_equal "unsupported", meter.state
    assert_nil meter.total
    assert_equal "Nenhum provedor de memória registra o uso: o custo do mês não é estimado.", meter.note
    assert_not_requested :get, %r{/llm-requests}
  end

  test "keeps to the calendar month of the machine's zone, at its edges, in the table as in the trace" do
    # 23:30 on New Year's Eve in the UTC-3 zone is 02:30 on New Year's Day in UTC; 02:30 on 1 December in UTC is 23:30 on
    # 30 November in the UTC-3 zone. A row's day is the machine's own zone's day (B-14) and stands as written; only the
    # trace's window re-zones with the caller.
    @fake.record_llm_requests("brain", [ call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-31T23:30:00-03:00", input: 1_000, output: 100) ])
    @fake.record_llm_requests("brain", [ call(operation: "reflect", model: "claude-haiku-5-5", started_at: "2026-12-01T02:30:00+00:00", input: 1_000, output: 100) ])
    folded_day Date.new(2026, 12, 31), source: "decider", model: "hs-decide-1-flash", calls: 1, price: Price.local
    folded_day Date.new(2026, 11, 30), source: "decider", model: "hs-decide-1-flash", calls: 1, price: Price.local

    utc3 = Memory::CostMeter.new(now: Time.new(2026, 12, 31, 23, 59, 0, "-03:00"))
    utc = Memory::CostMeter.new(now: Time.new(2026, 12, 31, 23, 59, 0, "UTC"))

    assert_equal [ "retain", "2026-12" ], [ utc3.rows.select { it.kind == "llm" }.sole.operation, utc3.as_json["month"] ], "New Year's Eve at 23:30 counts in December in the UTC-3 zone"
    assert_equal 1, utc3.rows.count { it.kind == "decider" }, "the fold's 30 November day stays out of December"
    assert_equal "reflect", utc.rows.select { it.kind == "llm" }.sole.operation, "and 02:30 on 1 December in UTC counts in December there, where 23:30 on 31 December in UTC-3 is already January"
    assert_equal 1, utc.rows.count { it.kind == "decider" }, "the table's day is the machine's zone's, so its 31 December row is December's in either zone"
    windows = []
    assert_requested :get, %r{/banks/brain/llm-requests\?}, times: 2 do |request|
      windows << URI.decode_www_form(request.uri.query).to_h.slice("start_date", "end_date")
      true
    end
    assert_equal [
      { "start_date" => "2026-12-01T00:00:00-03:00", "end_date" => "2027-01-01T00:00:00-03:00" },
      { "start_date" => "2026-12-01T00:00:00Z", "end_date" => "2027-01-01T00:00:00Z" }
    ], windows.sort_by { it.values }
    assert_equal [ "dezembro de 2026", "dezembro de 2026" ], [ utc3.month_label, utc.month_label ]
  end

  test "reads the machine's clock in the machine's zone by default" do
    @fake.record_llm_requests("brain", [ call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-31T23:30:00-03:00", input: 1_000, output: 100) ])
    travel_to Time.new(2026, 12, 31, 23, 59, 0, "UTC")

    ENV["TZ"] = "UTC"
    Current.reset
    assert_equal 0, Memory::CostMeter.new.calls, "01:59 on 1 January in UTC: the month is January"

    ENV["TZ"] = "America/Sao_Paulo"
    Current.reset
    meter = Memory::CostMeter.new
    assert_equal [ 1, "2026-12" ], [ meter.calls, meter.as_json["month"] ], "20:59 on 31 December in the UTC-3 zone: the month is December"
  end

  test "refuses a log the provider answers outside the contract, and reads no number from it" do
    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"), provider: provider_answering(usage: [ "priced" ]))

    assert_equal "unavailable", meter.state
    assert_nil meter.total
  end

  private
    # `retain` extraction calls on the first days of the month, each 1.000 tokens in and 500 out, then `reflect` ones.
    def record(retain:, reflect: 0)
      rows = Array.new(retain) { |index| call(operation: "retain", model: "claude-haiku-5-5", started_at: format("2026-12-%02dT10:00:00+00:00", index + 1), input: 1_000, output: 500) }
      @fake.record_llm_requests("brain", rows + Array.new(reflect) { call(operation: "reflect", model: "claude-haiku-5-5", started_at: "2026-12-18T10:00:00+00:00", input: 4_000, output: 2_000) })
    end

    def call(operation:, model:, started_at:, scope: nil, input:, output:)
      { id: SecureRandom.uuid, operation:, scope:, model:, status: "success", started_at:, input_tokens: input, output_tokens: output }
    end

    # One row of Brain's own record: a folded day of the server's calls, or the decider's calls of a day, with
    # the price snapshot it was priced at.
    def folded_day(day, source: "server", operation: nil, model:, calls: 1, input: 0, output: 0, recorded: "tokens", price: nil)
      snapshot = if price
        { price_input: price.input, price_output: price.output, price_request: price.request,
          price_source: price.source, price_measured_on: price.measured_on }
      else
        {}
      end

      Memory::Usage.create!(day:, source:, kind: source == "decider" ? "decider" : "llm", operation: source == "decider" ? "same_task" : operation,
        model:, calls:, input_tokens: input, output_tokens: output, recorded:,
        fold_key: (JSON.generate([ day.to_s, "llm", operation, model ]) if source == "server"), **snapshot)
    end

    # The register's entries of calls Brain made to the decider: the audit log, which the meter no longer reads.
    def decider_calls(count, place:, at: "2026-12-15T10:00:00+00:00", allowed: true)
      count.times do
        EgressEntry.create!(purpose: "memory.decider", host: place == "local" ? "127.0.0.1" : "api.openai.com", classification: place,
          allowed:, bytes_out: 120, payload_class: "owner_text", created_at: at)
      end
    end

    # The registry entry of a provider whose class answers `usage:` with the given value, or has no `usage` at all.
    def provider_answering(usage: nil, with_usage: true)
      klass = Class.new { define_singleton_method(:usage) { |*| usage } if with_usage }
      name = "StubCostProvider#{SecureRandom.hex(4)}"
      Object.const_set(name, klass)
      Struct.new(:extension, :attributes).new("hindsight", { provider: name })
    end
end
