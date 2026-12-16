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

  private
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
