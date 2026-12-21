require "test_helper"

# The monthly cost meter (P5-09; H-01, spec/05 §7; Brain 2's cost-meter cases): the calendar month in the machine's
# zone, by operation, the decider included, every dollar the model's own (recorded usage × the measured price), a row
# without a price saying "custo não estimado", and a state that never shows a number in place of one it could not read.
class Memory::CostMeterTest < ActiveSupport::TestCase
  include MachineZone

  MemoryProvider = Brain::Extensions::MemoryProvider
  Price = MemoryProvider::Price

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
  end

  test "reads nothing when memory is off, and says zero without asking the server" do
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
    decider_calls 3, place: "local", at: "2026-12-15T10:00:00+00:00"
    decider_calls 2, place: "remote", at: "2026-12-16T10:00:00+00:00"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal "measured", meter.state
    assert_equal %w[ llm llm embedding decider decider ], meter.rows.map(&:kind)
    assert_equal [ "reflect", "retain", "retain", "same_task", "same_task" ], meter.rows.map(&:operation)
    assert_equal [ 2, 10, 1, 3, 2 ], meter.rows.map(&:requests)
    assert_equal [ 8_000, 10_000, 48_000, 0, 0 ], meter.rows.map(&:input_tokens)
    assert_equal [ 4_000, 5_000, 0, 0, 0 ], meter.rows.map(&:output_tokens)
    # At Haiku's measured price: 10.000 in at 0,10 and 5.000 out at 0,50 by the million; reflect's 8.000 and 4.000.
    assert_equal BigDecimal("0.0035"), meter.rows.second.cost
    assert_equal BigDecimal("0.0028"), meter.rows.first.cost
    assert_equal BigDecimal(0), meter.rows.third.cost, "the local embeddings cost nothing"
    assert_equal BigDecimal(0), meter.rows.fourth.cost, "the local decider's calls cost nothing"
    assert_nil meter.rows.fifth.cost, "a hosted decider's calls were counted but never their tokens"
    assert_equal "calls", meter.rows.fifth.recorded
    assert_equal "gpt-6-luna", meter.rows.fifth.model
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

  test "is complete when every row is priced and the server keeps the whole month" do
    record retain: 10
    decider_calls 3, place: "local"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert meter.complete?
    assert_not meter.truncated?
    assert_equal "O custo do mês até agora, pelo que o servidor registrou e pelos preços medidos de cada provedor.", meter.note
    assert_equal "0.0035", meter.as_json["total"]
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

  test "counts the decider's calls Brain made this month, allowed ones only, apart from other purposes" do
    MemorySetup.current.update!(providers: { "llm" => "anthropic", "decider" => "local" })
    decider_calls 2, place: "local", at: "2026-12-15T10:00:00+00:00"
    decider_calls 1, place: "local", at: "2026-11-30T23:00:00+00:00"
    decider_calls 4, place: "remote", at: "2026-12-16T10:00:00+00:00", allowed: false
    EgressEntry.create!(purpose: "memory.server", host: "127.0.0.1", classification: "local", allowed: true, bytes_out: 10,
      payload_class: "none", created_at: "2026-12-16T10:00:00+00:00")

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal [ [ "local", 2 ] ], meter.rows.map { [ it.price.local? ? "local" : "hosted", it.requests ] }
    assert_equal "hs-decide-1-flash", meter.rows.sole.model
    assert_equal "decisão", I18n.t(meter.rows.sole.operation, scope: "settings.memory.cost.operations")
  end

  test "keeps to the calendar month of the machine's zone, at its edges" do
    # 23:30 on New Year's Eve in the UTC-3 zone is 02:30 on New Year's Day in UTC; 02:30 on 1 December in UTC is 23:30 on
    # 30 November in the UTC-3 zone.
    @fake.record_llm_requests("brain", [ call(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-31T23:30:00-03:00", input: 1_000, output: 100) ])
    @fake.record_llm_requests("brain", [ call(operation: "reflect", model: "claude-haiku-5-5", started_at: "2026-12-01T02:30:00+00:00", input: 1_000, output: 100) ])

    utc3 = Memory::CostMeter.new(now: Time.new(2026, 12, 31, 23, 59, 0, "-03:00"))
    utc = Memory::CostMeter.new(now: Time.new(2026, 12, 31, 23, 59, 0, "UTC"))

    assert_equal [ "retain", "2026-12" ], [ utc3.rows.sole.operation, utc3.as_json["month"] ], "New Year's Eve at 23:30 counts in December in the UTC-3 zone"
    assert_equal "reflect", utc.rows.sole.operation, "and 02:30 on 1 December in UTC counts in December there, not at 23:30 on 30 November in the UTC-3 zone"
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
      Struct.new(:attributes).new({ provider: name })
    end
end
