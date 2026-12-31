require "test_helper"

# Memory::Sync (P5-03, spec/05 §2) against the fake Hindsight, through the hindsight extension's provider and client:
# pending documents are sent and removed ones forgotten; an unchanged document is never sent again; queued stores are
# tracked until done; failures wait longer after each try; writes ask for one debounced run; a rebuild sends everything
# again, only for the owner, and only as previewed.
class Memory::SyncTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  MEMORY = "http://127.0.0.1:8890/v1/default/banks/brain/memories"
  KNOWLEDGE = "http://127.0.0.1:8890/v1/default/knowledge-banks/brain-knowledge/ingest"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
  end

  teardown do
    Memory::Sync.store = nil
  end

  test "sends every document to its bank, under its code, with its tags, and confirms the queued ones" do
    report = sync

    corpus = Memory::Corpus.new.documents
    assert_equal corpus.size, report.sent
    assert_equal corpus.count { it.bank == "memory" }, report.pending, "retains to the memory bank are queued"
    assert_equal corpus.count { it.bank == "memory" }, sync.confirmed
    assert_equal corpus.reject { it.bank == "knowledge" }.map(&:id).sort, @fake.banks.fetch("brain")[:documents].keys.sort
    assert_equal %w[ SRC-0905 ], @fake.knowledge_banks.fetch("brain-knowledge").keys
    assert_equal %w[ pessoa:caio-demo pessoa:voce prov:observado tipo:decisao ], @fake.banks.dig("brain", :documents, "DEC-0902", :tags)
    assert_equal({ "retain_extraction_mode" => "chunks", "enable_observations" => false }, @fake.banks.dig("brain", :config))
    assert Memory::Document.all.all? { it.state == "stored" && it.stored_at.present? }
  end

  test "never sends an unchanged document again" do
    sync
    WebMock.reset_executed_requests!

    report = sync

    assert_equal 0, report.sent
    assert_equal 0, report.pending
    assert_not_requested :post, MEMORY
    assert_not_requested :post, KNOWLEDGE
    assert_not_requested :delete, /.*/
  end

  test "sends only the document that changed" do
    sync
    WebMock.reset_executed_requests!

    acting_as(:owner) { decisions(:vespera_natal).update!(rationale: "Os padeiros passam a noite com as famílias.") }
    report = sync

    assert_equal 1, report.sent
    assert_requested :post, MEMORY, times: 1 do |request|
      JSON.parse(request.body)["items"].map { it["document_id"] } == %w[ DEC-0903 ]
    end
    assert_includes @fake.banks.dig("brain", :documents, "DEC-0903", :text), "Os padeiros passam a noite"
  end

  test "forgets a removed document, and moves one whose reference flag changed" do
    sync

    acting_as(:owner) { originals(:slack_forno).discard(reason: "duplicado do canal") }
    acting_as(:owner) { originals(:manual_forno).reclassify(reference: false) }
    report = sync

    assert_equal 2, report.forgotten
    assert_not @fake.banks.dig("brain", :documents).key?("SRC-0904")
    assert_empty @fake.knowledge_banks.fetch("brain-knowledge")
    assert @fake.banks.dig("brain", :documents).key?("SRC-0905")
    assert_equal [ "memory" ], Memory::Document.where(document_id: "SRC-0905").pluck(:bank)
    assert_not Memory::Document.exists?(document_id: "SRC-0904")
  end

  test "forgets a document the bank already lost" do
    sync
    @fake.banks.dig("brain", :documents).delete("WIN-0902")

    wins(:vitrine_natal).destroy!

    assert_equal 1, sync.forgotten
    assert_not Memory::Document.exists?(document_id: "WIN-0902")
  end

  test "tracks a queued store until the server finishes it" do
    @fake.holding = true

    first = sync
    assert_equal first.sent - 1, first.pending, "all but the knowledge document, ingested at once"
    assert_equal Memory::Document.where(bank: "memory").count, Memory::Document.queued.count
    assert Memory::Document.queued.all? { it.operation_id.present? }

    still = sync
    assert_equal 0, still.sent, "a queued document is not sent again"
    assert_equal 0, still.confirmed

    @fake.settle
    done = sync
    assert_equal Memory::Document.where(bank: "memory").count, done.confirmed
    assert_equal 0, done.pending
    assert_equal 0, Memory::Document.queued.count
  end

  test "sends a document again, after a wait, when its queued store failed" do
    @fake.holding = true
    sync
    @fake.drop
    @fake.holding = false

    sync
    failed = Memory::Document.find_by!(document_id: "DEC-0901")
    assert_equal [ "failed", 1 ], [ failed.state, failed.attempts ]
    assert_in_delta 1.minute.from_now, failed.retry_at, 2.seconds
    WebMock.reset_executed_requests!

    sync
    assert_not_requested :post, MEMORY

    travel 61.seconds do
      sync
      assert_requested :post, MEMORY, times: 1
      assert_equal [ "queued", 0 ], [ failed.reload.state, failed.attempts ]
    end
  end

  test "sends an edited document again, after a wait, when its queued store failed while the bank kept the older copy" do
    sync
    acting_as(:owner) { decisions(:vespera_natal).update!(rationale: "Os padeiros passam a noite com as famílias.") }
    @fake.holding = true
    sync

    still = sync
    assert_equal [ 0, "queued" ], [ still.confirmed, Memory::Document.find_by!(document_id: "DEC-0903").state ], "the older copy is not this store"

    @fake.drop
    @fake.holding = false
    sync
    failed = Memory::Document.find_by!(document_id: "DEC-0903")
    assert_equal [ "failed", 1 ], [ failed.state, failed.attempts ]
    assert_not_includes @fake.banks.dig("brain", :documents, "DEC-0903", :text), "Os padeiros passam a noite"
    WebMock.reset_executed_requests!

    travel 61.seconds do
      sync
      assert_requested :post, MEMORY, times: 1 do |request|
        JSON.parse(request.body)["items"].map { it["document_id"] } == %w[ DEC-0903 ]
      end
      assert_includes @fake.banks.dig("brain", :documents, "DEC-0903", :text), "Os padeiros passam a noite"
      assert_equal 1, sync.confirmed
    end
  end

  test "stops when the server does not answer, and waits longer after each try" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    report = sync

    assert_equal 0, report.sent
    assert_equal Memory::Corpus.new.documents.size, report.pending
    attempted = Memory::Document.where(bank: "memory")
    assert attempted.any?
    assert attempted.all? { it.state == "failed" && it.attempts == 1 }
    assert_not Memory::Document.exists?(bank: "knowledge"), "the run stopped before the knowledge bank"
    assert_requested :any, FakeHindsight::ROOT, times: 1

    travel 61.seconds do
      sync
      assert_equal [ 2 ], Memory::Document.where(bank: "memory").distinct.pluck(:attempts)
      assert_in_delta 5.minutes.from_now, Memory::Document.where(bank: "memory").first.retry_at, 2.seconds
    end
  end

  test "goes on to the other documents when the extension breaks on some, and stops in words when it lacks a library" do
    parcial = Class.new do
      def self.store(_documents, bank:) = bank == "memory" ? nil.fatiar : {}
      def self.forget(*, **) = require("soro/que_nao_veio")
    end

    stub_const(self.class, :Parcial, parcial, exists: false) do
      provider = Data.define(:extension, :attributes).new(extension: "soro", attributes: { provider: "#{self.class}::Parcial" })
      assert_equal Memory::Corpus.new.documents.count { it.bank == "knowledge" }, Memory::Sync.new(provider:).run.sent
      assert_match "fatiar", Memory::Document.find_by!(document_id: "DEC-0901").last_error

      removed = Memory::Document.create!(bank: "memory", document_id: "SRC-9999", signature: "antiga", state: "stored", stored_at: 1.hour.ago)
      assert_equal 0, Memory::Sync.new(provider:).run.sent
      assert_equal I18n.t("memory.provider.broken", extension: "soro"), removed.reload.last_error
    end
  end

  test "sends a document after a failure that answered, without stopping the other bank" do
    stub_request(:post, MEMORY).to_return(status: 500, body: { detail: "pg0 indisponível" }.to_json)

    report = sync

    assert_equal 1, report.sent, "the knowledge bank still got its document"
    assert_match "pg0 indisponível", Memory::Document.find_by!(document_id: "DEC-0901").last_error
  end

  test "sends nothing while the extension is off or memory is set to none" do
    extensions(:hindsight).update!(enabled: false)
    assert_equal 0, sync.sent

    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "none")
    assert_equal 0, sync.sent

    assert_not_requested :any, FakeHindsight::ROOT
    assert_equal 0, Memory::Document.count
  end

  test "syncs the same from every presence, recording no event" do
    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        acting_as(who) { sync }
      end
    end

    assert_equal Memory::Corpus.new.documents.size, Memory::Document.count
  end

  test "asks for one debounced run after writes, and none while memory is off" do
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new

    assert_enqueued_jobs 2, only: Memory::SyncJob do
      acting_as(:owner) { decisions(:vespera_natal).update!(context: "Véspera de Natal") }
      acting_as(:owner) { wins(:vitrine_natal).revise(impact: "Mais clientes na véspera") }
    end

    tokens = enqueued_jobs.select { it["job_class"] == "Memory::SyncJob" }.map { it["arguments"].first }
    assert_no_difference(-> { Memory::Document.count }, "a replaced request does nothing") do
      Memory::SyncJob.perform_now(tokens.first)
    end
    Memory::SyncJob.perform_now(tokens.last)
    assert_equal Memory::Corpus.new.documents.size, Memory::Document.count

    clear_enqueued_jobs
    extensions(:hindsight).update!(enabled: false)
    assert_no_enqueued_jobs(only: Memory::SyncJob) { acting_as(:owner) { decisions(:vespera_natal).update!(context: "Natal") } }
  end

  test "waits the debounce window before running" do
    freeze_time do
      assert_enqueued_with(job: Memory::SyncJob, at: Memory::Sync::DEBOUNCE.from_now) { Memory::Sync.request_later }
    end
  end

  test "asks again for what is left to forget, and is in step only once the server holds what Brain has" do
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new
    before = 1.second.ago
    2.times { sync }
    assert Memory::Sync.in_step_since?(before)

    travel 1.minute
    gone = 1.second.ago
    Memory::Document.create!(bank: "memory", document_id: "SRC-9999", signature: "x", state: "stored")
    WebMock.reset!
    stub_request(:any, FakeHindsight::ROOT).to_timeout
    assert_enqueued_jobs(1, only: Memory::SyncJob) { Current.set(presence: "system") { Memory::Sync.run_requested("só") } }
    assert_equal 1, sync.pending
    assert_not Memory::Sync.in_step_since?(gone)

    # A server that does not answer makes it wait longer after each try, as one that refuses does.
    row = Memory::Document.find_by!(document_id: "SRC-9999")
    waits = 6.times.map do
      travel_to row.reload.retry_at + 1.second
      sync
      row.reload.retry_at - Time.current
    end
    assert_equal [ 5.minutes, 30.minutes, 2.hours, 12.hours, 12.hours, 12.hours ].map(&:to_f), waits.map(&:round).map(&:to_f)

    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    travel_to row.retry_at + 1.second
    assert_equal [ 1, 0 ], sync.then { [ it.forgotten, it.pending ] }
    assert Memory::Sync.in_step_since?(gone)

    travel 1.minute
    MemorySetup.create!(mode: "none")
    off = 1.second.ago
    sync
    assert_not Memory::Sync.in_step_since?(off), "off says nothing of the server"
  end

  test "asks again for what is left pending" do
    @fake.holding = true

    freeze_time do
      assert_enqueued_with(job: Memory::SyncJob, at: Memory::Document::BACKOFF.first.from_now) do
        Current.set(presence: "system") { Memory::Sync.run_requested("só") }
      end
    end
  end

  test "previews a rebuild with its documents, tokens and cost" do
    preview = Memory::Sync.new.preview

    assert_equal 1, preview.documents["knowledge"]
    assert_equal Memory::Corpus.new.documents.count { it.bank == "memory" }, preview.documents["memory"]
    assert_operator preview.tokens, :>, 0
    assert_equal "embed", preview.mode
    assert_nil preview.cost
    assert_equal "sem custo de LLM neste modo", preview.cost_label

    assert_nil preview.cost_covers

    MemorySetup.create!(mode: "full")
    assert_equal "custo não estimado", Memory::Sync.new.preview.cost_label
  end

  # P5-09: the preview estimates at the LLM's measured price, and not at all without one; what it counts is Memory::ReadingCost's.
  test "previews at the LLM's measured price, saying what the cost counts" do
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    preview = Memory::Sync.new.preview

    assert_equal Memory::ReadingCost.new.of(Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:content)), preview.cost
    assert_match(/\Acusto estimado: US\$ \d+,\d{2}\z/, preview.cost_label)
    assert_match "modelos mentais", preview.cost_covers

    MemorySetup.current.update!(providers: { "llm" => "custom" }, base_urls: { "llm" => "https://llm.example.com/v1" }, models: { "default" => "modelo-proprio" })
    unpriced = Memory::Sync.new.preview

    assert_nil unpriced.cost
    assert_equal "custo não estimado", unpriced.cost_label

    MemorySetup.current.update!(base_urls: { "llm" => "http://localhost:1234/v1" })
    assert_match "roda nesta máquina", Memory::Sync.new.preview.cost_label
  end

  test "rebuilds for the owner: forgets every document and sends everything again" do
    sync
    preview = Memory::Sync.new.preview
    WebMock.reset_executed_requests!

    report = acting_as(:owner) { Memory::Sync.new.rebuild(digest: preview.digest) }

    assert_equal Memory::Corpus.new.documents.size, report.forgotten
    assert_equal Memory::Corpus.new.documents.size, report.sent
    assert_requested :delete, %r{/documents/}, times: report.forgotten
  end

  test "refuses a rebuild whose preview is stale, or without the owner" do
    sync
    preview = Memory::Sync.new.preview
    acting_as(:owner) { decisions(:vespera_natal).update!(context: "mudou depois da prévia") }
    WebMock.reset_executed_requests!

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::Sync.new.rebuild(digest: preview.digest) } }
    assert_equal I18n.t("memory.rebuild.stale"), error.message

    digest = Memory::Sync.new.preview.digest
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Memory::Sync.new.rebuild(digest:) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Memory::Sync.new.rebuild(digest:) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:system) { Memory::Sync.new.rebuild(digest:) } }
    assert_nothing_raised { acting_as(:relay) { Memory::Sync.new.rebuild(digest:) } }
  end

  private
    def sync
      Memory::Sync.new.run
    end
end
