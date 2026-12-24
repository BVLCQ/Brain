require "test_helper"

# The hindsight extension's memory provider (P5-03, spec/05 §2 and §4) against the fake Hindsight: the Core's memory
# and knowledge banks are `brain` and `brain-knowledge`, each created on first use; retains are queued and tracked; a
# document the bank lacks is already forgotten; a server that does not answer is the contract's Unavailable. Every call
# goes through the client, so each is listed in the egress register as local.
class Hindsight::ProviderTest < ActiveSupport::TestCase
  Document = Brain::Extensions::MemoryProvider::Document

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
  end

  test "is the hindsight extension's registered memory provider" do
    assert_equal "Hindsight::Provider", Brain::Extensions.registry.memory_provider_of("hindsight").attributes[:provider]
    assert_includes Brain::Extensions.registry.manifest("hindsight").capabilities, "memory.recall"
  end

  test "creates the memory bank for embed mode on first use, and queues the retain" do
    operations = Hindsight::Provider.store([ decision, win ], bank: "memory")

    assert_equal %w[ DEC-0146 WIN-0146 ], operations.keys
    assert_equal 1, operations.values.uniq.size
    assert_match(/\A\h{8}-/, operations.values.first)
    assert_equal({ "retain_extraction_mode" => "chunks", "enable_observations" => false }, @fake.banks.dig("brain", :config))
    assert_equal %w[ tipo:decisao pessoa:marina-demo ].sort, @fake.banks.dig("brain", :documents, "DEC-0146", :tags)
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/memories", body: /"async":true\}\z/

    Hindsight::Provider.store([ decision ], bank: "memory")
    assert_requested :put, "http://127.0.0.1:8890/v1/default/banks/brain", times: 1
  end

  # P5-01: the runtime's verify sequence, at the server the Core started, the probe stored at once and gone after.
  test "runs each check of the verify sequence against the server it is told, storing the probe at once and deleting it" do
    server = "http://127.0.0.1:8893"

    Brain::Extensions::MemoryProvider::CHECKS.each do |check|
      assert Hindsight::Provider.check(check, server:), check
      assert @fake.banks.dig("brain", :documents, Hindsight::Provider::PROBE_ID), "stored, then recalled" if check == "recall"
    end

    assert_nil @fake.banks.dig("brain", :documents, Hindsight::Provider::PROBE_ID)
    assert_requested :post, "#{server}/v1/default/banks/brain/memories", body: /"async":false\}\z/
    assert_not_requested :any, /127\.0\.0\.1:8890/
    assert_raises(ArgumentError) { Hindsight::Provider.check("reflect", server:) }
  end

  # P5-10b: the facts the bank holds (the server's own count) and its version, for the Bancos and Servidor cards.
  test "answers the facts a bank holds and the server's version, and a bank the server lacks holds none" do
    Hindsight::Provider.store([ decision, win ], bank: "memory")

    assert_equal 2, Hindsight::Provider.facts("memory")
    assert_equal 0, Hindsight::Provider.facts("knowledge")
    assert_equal "1.3.0", Hindsight::Provider.version

    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain-knowledge/stats").to_return(body: { detail: "Bank not found" }.to_json, status: 404)
    assert_equal 0, Hindsight::Provider.facts("knowledge"), "a bank the server does not hold yet answers zero"
    stub_request(:any, %r{/stats\z}).to_raise(Errno::ECONNREFUSED)
    assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.facts("memory") }
  end

  test "says why a check failed, in words, and treats a server that does not answer as unavailable" do
    stub_request(:get, "http://127.0.0.1:8890/health").to_return(body: { status: "healthy", database: "disconnected" }.to_json)
    error = assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.check("health", server: "http://127.0.0.1:8890") }
    assert_equal I18n.t("hindsight.checks.unhealthy"), error.message

    @fake.banks["brain"] = { config: {}, documents: {} }
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories/recall").to_return(body: { results: [] }.to_json)
    error = assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.check("recall", server: "http://127.0.0.1:8890") }
    assert_equal I18n.t("hindsight.checks.not_recalled"), error.message

    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories").to_return(status: 500, body: { detail: "falhou" }.to_json)
    error = assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.check("store", server: "http://127.0.0.1:8890") }
    assert_equal I18n.t("hindsight.checks.failed", status: 500), error.message

    stub_request(:get, "http://127.0.0.1:8890/health").to_raise(Errno::ECONNREFUSED)
    error = assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.check("health", server: "http://127.0.0.1:8890") }
    assert_equal I18n.t("hindsight.checks.unreachable"), error.message, "the owner reads words, never an exception's name"
    assert_no_match(/Errno|::/, error.message)
  end

  test "talks to the server where the Core's runtime started it" do
    Memory::Runtime::State.new(@health_machine.data_dir).update(port: 8894)

    Hindsight::Provider.store([ decision ], bank: "memory")

    assert_requested :post, "http://127.0.0.1:8894/v1/default/banks/brain/memories"
  end

  test "creates the knowledge bank on first use and ingests the reference as written" do
    assert_equal({ "SRC-0905" => nil }, Hindsight::Provider.store([ manual ], bank: "knowledge"))

    kept = @fake.knowledge_banks.dig("brain-knowledge", "SRC-0905")
    assert_equal [ manual.content, "SRC-0905.md" ], kept.values_at(:text, :filename)
    assert_equal({ "SRC-0905" => "done" }, Hindsight::Provider.status({ "SRC-0905" => manual }, bank: "knowledge"))
  end

  test "answers a queued retain pending while the bank works, done once held, failed once lost" do
    @fake.holding = true
    Hindsight::Provider.store([ decision ], bank: "memory")
    assert_equal({ "DEC-0146" => "pending" }, Hindsight::Provider.status({ "DEC-0146" => decision }, bank: "memory"))

    @fake.settle
    assert_equal({ "DEC-0146" => "done" }, Hindsight::Provider.status({ "DEC-0146" => decision }, bank: "memory"))

    Hindsight::Provider.store([ win ], bank: "memory")
    @fake.drop
    assert_equal({ "WIN-0146" => "failed" }, Hindsight::Provider.status({ "WIN-0146" => win }, bank: "memory"))
  end

  test "answers a queued edit pending, then failed, while the bank holds only the older copy" do
    Hindsight::Provider.store([ decision ], bank: "memory")
    edited = decision.with(content: "Usar só o forno a lenha.", tags: %w[ tipo:decisao ])

    @fake.holding = true
    Hindsight::Provider.store([ edited ], bank: "memory")
    assert_equal({ "DEC-0146" => "pending" }, Hindsight::Provider.status({ "DEC-0146" => edited }, bank: "memory"))
    assert_equal({ "DEC-0146" => "done" }, Hindsight::Provider.status({ "DEC-0146" => nil }, bank: "memory"), "any copy, with nothing to match")

    @fake.drop
    assert_equal({ "DEC-0146" => "failed" }, Hindsight::Provider.status({ "DEC-0146" => edited }, bank: "memory"))
    assert_equal({ "DEC-0146" => "done" }, Hindsight::Provider.status({ "DEC-0146" => decision }, bank: "memory"))
  end

  test "recalls each bank with its label and the code it cites, up to the limit" do
    Hindsight::Provider.store([ decision, win ], bank: "memory")
    Hindsight::Provider.store([ manual ], bank: "knowledge")

    memory = Hindsight::Provider.recall("forno misto lenha", bank: "memory", limit: 1)
    knowledge = Hindsight::Provider.recall("lenha seca brasas", bank: "knowledge", limit: 5)

    assert_equal [ [ "memory", "DEC-0146", "[observado]", 1.0 ] ], memory.map { [ it.bank, it.code, it.label, it.score ] }
    assert_equal [ [ "knowledge", "SRC-0905", "[doc]" ] ], knowledge.map { [ it.bank, it.code, it.label ] }
    assert_includes knowledge.first.excerpt, "varrer as brasas"
  end

  test "recalls nothing from a bank that does not exist yet" do
    assert_empty Hindsight::Provider.recall("fermento", bank: "memory", limit: 5)
    assert_empty Hindsight::Provider.recall("fermento", bank: "knowledge", limit: 5)
  end

  test "forgets a document, and counts one the bank lacks as forgotten" do
    Hindsight::Provider.store([ decision ], bank: "memory")
    Hindsight::Provider.store([ manual ], bank: "knowledge")

    assert Hindsight::Provider.forget("DEC-0146", bank: "memory")
    assert Hindsight::Provider.forget("DEC-0146", bank: "memory")
    assert Hindsight::Provider.forget("SRC-0905", bank: "knowledge")
    assert Hindsight::Provider.forget("SRC-0905", bank: "knowledge")
    assert_empty @fake.banks.dig("brain", :documents)
  end

  test "raises the contract's Unavailable when the server does not answer, and still lists the call" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.store([ decision ], bank: "memory") }
    assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.forget("DEC-0146", bank: "knowledge") }
    assert_equal [ [ "memory.server", "127.0.0.1", "local" ] ], EgressEntry.distinct.pluck(:purpose, :host, :classification)
  end

  test "raises Failed on an error the server answered" do
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories").to_return(status: 500, body: { detail: "pg0 indisponível" }.to_json)

    assert_equal 500, assert_raises(Hindsight::Client::Failed) { Hindsight::Provider.store([ decision ], bank: "memory") }.status
  end

  test "lists every call as local owner text or metadata, never sending anything while the extension is off" do
    Hindsight::Provider.store([ decision ], bank: "memory")
    assert_equal %w[ metadata none owner_text ], EgressEntry.distinct.order(:payload_class).pluck(:payload_class)

    extensions(:hindsight).update!(enabled: false)
    assert_raises(Brain::Extensions::Refused) { Hindsight::Provider.store([ decision ], bank: "memory") }
  end

  # P5-07: reflect and the mental models, through the contract's types.
  test "reflects from the memory bank, and answers an empty reflection while the bank does not exist" do
    assert_equal "", Hindsight::Provider.reflect("forno misto?").text

    Hindsight::Provider.store([ decision ], bank: "memory")
    reflection = Hindsight::Provider.reflect("forno misto?")

    assert_kind_of Brain::Extensions::MemoryProvider::Reflection, reflection
    assert_includes reflection.text, "forno misto"
    assert_includes Brain::Extensions.registry.manifest("hindsight").capabilities, Brain::Extensions::MemoryProvider::REFLECT_CAPABILITY
  end

  test "reads Brain 2's older answer field, when the server gives no text" do
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_return(body: { answer: "forno misto, a lenha e a gás" }.to_json)

    assert_equal "forno misto, a lenha e a gás", Hindsight::Provider.reflect("forno?").text
  end

  test "keeps a mental model once, creating the bank first, counting a second keep as already there" do
    spec = Brain::Extensions::MemoryProvider::MentalModelSpec.new(id: "mm-proj-91", name: "Reforma da loja — leitura atual",
      source_query: "Onde estamos com a Reforma da loja?", tags: %w[ proj:PROJ-91 ])

    assert Hindsight::Provider.keep_mental_model(spec)
    assert_not Hindsight::Provider.keep_mental_model(spec)
    assert_equal Hindsight::Provider::MENTAL_MODEL_TRIGGER.stringify_keys, @fake.banks.dig("brain", :mental_models, "mm-proj-91", "trigger")

    held = Hindsight::Provider.mental_models.sole
    assert_equal [ "mm-proj-91", nil, nil, false ], [ held.id, held.content, held.refreshed_at, held.refresh_failed ]

    assert Hindsight::Provider.refresh_mental_model("mm-proj-91")
    assert_equal Time.utc(2026, 12, 14, 9, 30), Hindsight::Provider.mental_model("mm-proj-91").refreshed_at

    assert Hindsight::Provider.forget_mental_model("mm-proj-91")
    assert Hindsight::Provider.forget_mental_model("mm-proj-91"), "a model the bank lacks is already forgotten"
    assert_nil Hindsight::Provider.mental_model("mm-proj-91")
    assert_empty Hindsight::Provider.mental_models
  end

  test "reads a failed refresh, and an unreadable date as none" do
    @fake.banks["brain"] = { name: "brain", config: {}, documents: {}, mental_models: {
      "mm-goal-91" => { "id" => "mm-goal-91", "name" => "x", "content" => "", "last_refreshed_at" => "ontem", "last_refresh_failed_at" => "2026-12-14T10:00:00Z" }
    } }

    held = Hindsight::Provider.mental_model("mm-goal-91")
    assert_equal [ nil, nil, true ], [ held.content, held.refreshed_at, held.refresh_failed ]
  end

  test "raises the contract's Unavailable when the server does not answer a reflect or a mental model" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    [ -> { Hindsight::Provider.reflect("forno?") }, -> { Hindsight::Provider.mental_models }, -> { Hindsight::Provider.refresh_mental_model("mm-proj-91") } ].each do |call|
      assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { call.call }
    end
  end

  # P5-09: the server's own record of its model calls, folded and priced for the cost meter. The fake's retention and
  # clock go together: the server keeps 35 days as of the test's own noon.
  test "answers the period's recorded calls folded by kind, operation and model, priced from the catalog or local" do
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    @fake.retention_days = 35
    @fake.now = Time.new(2026, 12, 18, 12, 0, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-14T10:00:00+00:00", input: 1_200, output: 300, cost_usd: 99),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-15T10:00:00+00:00", input: 800, output: 200),
      trace(operation: "reflect", model: "claude-haiku-5-5", started_at: "2026-12-16T10:00:00+00:00", input: 2_000, output: 500),
      trace(operation: "retain", scope: "embedding_document", model: "text-embedding-bge-m3", started_at: "2026-12-14T10:00:00+00:00", input: 5_000, output: 0),
      trace(operation: "retain", model: "modelo-novo", started_at: "2026-12-17T10:00:00+00:00", input: 100, output: 100),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-11-30T23:00:00+00:00", input: 9_999, output: 9_999)
    ])
    @fake.record_llm_requests("brain-knowledge", [
      trace(operation: nil, scope: "embedding_query", model: "fireworks/qwen3-embedding-8b", started_at: "2026-12-18T10:00:00+00:00", input: 50, output: 0)
    ])

    log = Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot)

    assert_equal 35, log.retention_days
    assert log.complete
    assert_equal [
      [ "embedding", nil, "fireworks/qwen3-embedding-8b", 1, 50, 0, "https://docs.fireworks.ai/serverless/pricing" ],
      [ "embedding", "retain", "text-embedding-bge-m3", 1, 5_000, 0, nil ],
      [ "llm", "reflect", "claude-haiku-5-5", 1, 2_000, 500, "https://platform.claude.com/docs/en/about-claude/pricing" ],
      [ "llm", "retain", "claude-haiku-5-5", 2, 2_000, 500, "https://platform.claude.com/docs/en/about-claude/pricing" ],
      [ "llm", "retain", "modelo-novo", 1, 100, 100, nil ]
    ], log.rows.map { [ it.kind, it.operation, it.model, it.requests, it.input_tokens, it.output_tokens, it.price&.source ] }
    assert log.rows.second.price.local?, "the slot's own model on this machine costs nothing"
    assert_nil log.rows.fifth.price
    assert_equal BigDecimal("0.0009"), log.rows.third.cost + log.rows.fourth.cost, "computed from the tokens, never the server's cost_usd"
    assert_equal BigDecimal("0.00045"), log.rows.fourth.cost
    assert_equal BigDecimal("0.000005"), log.rows.first.cost
    assert_requested :get, "http://127.0.0.1:8890/v1/default/banks/brain/llm-requests",
      query: { start_date: "2026-12-01T00:00:00-03:00", end_date: "2027-01-01T00:00:00-03:00", limit: "500", offset: "0" }
    assert_requested :get, %r{\Ahttp://127\.0\.0\.1:8890/v1/default/banks/brain-knowledge/llm-requests\?}
    assert_equal %w[ none none ], EgressEntry.where(purpose: "memory.server").order(:id).pluck(:payload_class)
  end

  test "reads the record a page at a time, and says it is not complete past its cap" do
    beyond = Hindsight::Provider::USAGE_PAGE * Hindsight::Provider::USAGE_PAGES_MAX + 1
    @fake.record_llm_requests("brain", Array.new(beyond) { |index| trace(operation: "retain", model: "gpt-6-luna", started_at: "2026-12-14T10:00:00+00:00", input: 1, output: 1, id: index) })

    log = Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot)

    assert_not log.complete
    assert_equal beyond - 1, log.rows.sole.requests, "every page but the one past the cap"
    assert_requested :get, %r{\Ahttp://127\.0\.0\.1:8890/v1/default/banks/brain/llm-requests\?}, times: Hindsight::Provider::USAGE_PAGES_MAX
  end

  # apps/brain #37: the server deletes its record as it goes (docs/reports/hindsight.md §3) and its answer counts the
  # survivors alone, so a period that begins before the server's line reads complete with fewer rows: the log says the
  # period was trimmed, and is no whole reading of it.
  test "reads a period the server's retention cut as complete in its pages but not whole, keeping the calls it still holds" do
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T13:30:00+00:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T16:00:00+00:00", input: 2_000, output: 1_000)
    ])
    # The line is 12:00 on the 20th in the zone: the 10:30 call is deleted, the 13:00 one held.
    cut = Time.new(2026, 12, 19, 0, 0, 0, "-03:00")...Time.new(2026, 12, 21, 0, 0, 0, "-03:00")
    from_the_line = Time.new(2026, 12, 20, 12, 0, 0, "-03:00")...Time.new(2026, 12, 21, 0, 0, 0, "-03:00")

    log = Hindsight::Provider.usage(period: cut, setup: MemorySetup.current.snapshot)

    assert log.complete, "every page the server still holds of the period was read"
    assert log.trimmed?(cut, now: @fake.now), "the period begins a day and a half before the server's line"
    assert_not log.whole?(cut, now: @fake.now), "so the reading reaches it partially, whatever its pages say"
    assert_equal [ 2_000 ], log.rows.map(&:input_tokens), "the call the server deleted is gone; the one it holds is kept"
    assert_equal 1, log.retention_days

    whole = Hindsight::Provider.usage(period: from_the_line, setup: MemorySetup.current.snapshot)

    assert_not whole.trimmed?(from_the_line, now: @fake.now)
    assert whole.whole?(from_the_line, now: @fake.now), "a window from the line on is a whole reading"
    assert_not Brain::Extensions::MemoryProvider::UsageLog.new(rows: []).trimmed?(cut, now: @fake.now), "a server that keeps everything trims nothing"
  end

  test "refuses the fake that names a retention without its clock, and the other way round" do
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-14T10:00:00+00:00", input: 1, output: 1) ])
    @fake.retention_days = 1

    error = assert_raises(ArgumentError) { Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot) }
    assert_match(/retention_days and now= go together/, error.message, "the any-window fake cannot come back by omission")

    @fake.retention_days = nil
    @fake.now = Time.new(2026, 12, 18, 12, 0, 0, "-03:00")

    assert_raises(ArgumentError) { Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot) }
  end

  test "counts a bank the server does not hold as nothing recorded, and a server that does not answer as unavailable" do
    log = Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot)

    assert_equal [], log.rows
    assert log.complete
    assert_nil log.retention_days
    assert_requested :get, %r{\Ahttp://127\.0\.0\.1:8890/v1/default/banks/brain/llm-requests\?}
    # Asked, and the server does not hold it: nothing recorded, nothing lost.
    assert_requested :get, %r{\Ahttp://127\.0\.0\.1:8890/v1/default/banks/brain-knowledge/llm-requests\?}

    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)
    assert_raises(Brain::Extensions::MemoryProvider::Unavailable) { Hindsight::Provider.usage(period: december, setup: MemorySetup.current.snapshot) }
  end

  private
    def december
      Time.new(2026, 12, 1, 0, 0, 0, "-03:00")...Time.new(2027, 1, 1, 0, 0, 0, "-03:00")
    end

    # A recorded call, as Hindsight 1.3 lists it.
    def trace(operation:, model:, started_at:, scope: nil, input:, output:, **extra)
      { id: SecureRandom.uuid, bank_id: "brain", operation:, scope:, provider: "anthropic", model:, status: "success", started_at:,
        ended_at: started_at, duration_ms: 1200, input_tokens: input, output_tokens: output, cached_tokens: 0, total_tokens: input + output, **extra }
    end
    def decision
      Document.new(id: "DEC-0146", bank: "memory", title: "Forno misto", content: "Usar um forno misto, a lenha e a gás.",
        tags: %w[ tipo:decisao pessoa:marina-demo ])
    end

    def win
      Document.new(id: "WIN-0146", bank: "memory", title: "Vitrine de Natal", content: "Vitrine de Natal montada.", tags: %w[ tipo:entrega ])
    end

    def manual
      Document.new(id: "SRC-0905", bank: "knowledge", title: "manual-do-forno.md",
        content: "# Manual do forno a lenha (demo)\n\nAcender com lenha seca, esperar duas horas, varrer as brasas antes de assar.",
        tags: %w[ classe:documents prov:doc ])
    end
end
