require "test_helper"

# How the memory bank reads documents (P5-13, spec/05 §2, H-01), on the fake Hindsight: the bank has the settings of the mode, made new
# or changed; what was sent under the other mode's is sent again only by a rebuild, and until his yes to it no document goes to the LLM
# (`llm_reads`, the fake's worst case) and the words say what the bank holds.
class Memory::ReadingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  RETAIN = "http://127.0.0.1:8890/v1/default/banks/brain/memories"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
  end

  test "keeps every text whole in full mode until he says yes to the cost, and no key is spent" do
    2.times { sync }
    mode "full"
    write_one
    2.times { sync }

    assert_equal "chunks", settings["retain_extraction_mode"]
    assert_empty @fake.llm_reads
    assert_equal I18n.t("memory.bank_reading.full", count: memory_ids.size), standing
    assert_includes @fake.banks.dig("brain", :documents, "DEC-0903", :text), "passam a noite", "what he writes still arrives"
  end

  test "gives a bank he said yes to the settings Brain 2 asked for, and reads each document once" do
    sync
    mode "full"
    rebuild
    sync

    assert_equal [ "custom", true, true ], settings.values_at("retain_extraction_mode", "enable_auto_consolidation", "enable_observations")
    assert_match "nunca invente", settings["retain_custom_instructions"]
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h, "each extracted once and consolidated once, and nothing of before"
    assert_nil standing

    @fake.llm_reads.clear
    sync
    assert_empty @fake.llm_reads, "what did not change is not read again"

    write_one
    sync
    assert_equal %w[ DEC-0903 ], @fake.llm_reads.uniq, "from the yes on, what he writes is read as it comes"
  end

  test "makes a new bank with the mode's settings, once he said yes" do
    mode "full"
    assert_equal I18n.t("memory.bank_reading.first"), standing
    assert_enqueued_with(job: Memory::SyncJob) { rebuild }

    assert_equal [ "custom", true ], settings.values_at("retain_extraction_mode", "enable_observations")
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  test "takes the LLM's settings off as he leaves full mode, with no yes to ask, and says what stays as it was read" do
    read_by_llm
    mode "embed"
    Memory::Runtime.new.check("bank")

    assert_equal [ "chunks", false, false ], settings.values_at("retain_extraction_mode", "enable_auto_consolidation", "enable_observations")
    assert_equal I18n.t("memory.bank_reading.embed", count: memory_ids.size), standing

    write_one
    2.times { sync }
    assert_empty @fake.llm_reads
    assert_equal I18n.t("memory.bank_reading.embed", count: memory_ids.size - 1), standing

    rebuild
    2.times { sync }
    assert_empty @fake.llm_reads
    assert_nil standing
  end

  test "sends nothing again when he goes and comes back having written nothing, and asks again when he wrote" do
    read_by_llm
    mode "embed"
    Memory::Runtime.new.check("bank")
    mode "full"
    WebMock.reset_executed_requests!
    sync
    assert_not_requested :post, RETAIN
    assert_nil standing

    mode "embed"
    write_one
    2.times { sync }
    mode "full"
    2.times { sync }

    assert_empty @fake.llm_reads, "a bank with one text kept whole is not read by the LLM by itself"
    assert_equal "chunks", settings["retain_extraction_mode"]
    assert_equal I18n.t("memory.bank_reading.full", count: 1), standing
  end

  test "changes nothing when the server refuses the settings, ignores them or does not answer, and says why" do
    2.times { sync }
    mode "full"
    before = [ @fake.banks.dig("brain", :documents).keys, rows ]
    digest = Memory::Sync.new.preview.digest

    @fake.refusing_settings = true
    assert_match(/Nada foi apagado nem enviado\. .*HTTP 422/, refused { rebuild(digest) })
    @fake.refusing_settings = false
    @fake.ignoring_settings = true
    assert_match(/Nada foi apagado nem enviado\. .*continua com os de antes/, refused { rebuild(digest) })
    stub_request(:any, FakeHindsight::ROOT).to_timeout
    assert_match "Nada foi apagado nem enviado.", refused { rebuild(digest) }

    assert_equal before, [ @fake.banks.dig("brain", :documents).keys, rows ]
    assert_empty @fake.llm_reads
  end

  test "takes up a rebuild cut in the middle with the yes he gave, and never half and half" do
    2.times { sync }
    mode "full"
    gone = 0
    stub_request(:any, FakeHindsight::ROOT).to_rack(->(env) { env["REQUEST_METHOD"] == "DELETE" && (gone += 1) > 2 ? raise(Errno::ECONNREFUSED) : @fake.call(env) })
    assert_match "com o sim que você já deu", refused { rebuild }
    assert_empty @fake.llm_reads

    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    2.times { sync }
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h, "what the cut left there goes before the LLM reads anything"
    assert_equal memory_ids, @fake.banks.dig("brain", :documents).keys.sort
    assert_nil standing
  end

  test "stops a sync at work when he changes the mode under it" do
    read_by_llm
    write_one
    Memory::Document.find_by!(document_id: "DEC-0902").update!(state: "queued")
    stub_request(:any, FakeHindsight::ROOT).to_rack(lambda do |env|
      # Another request of his writes it, while this one only asks.
      ActiveRecord::Base.while_preventing_writes(false) { MemorySetup.current.update!(mode: "embed") } if env["PATH_INFO"].end_with?("/stats")
      @fake.call(env)
    end)
    WebMock.reset_executed_requests!

    assert_equal 1, sync.pending
    assert_not_requested :post, RETAIN
    assert_empty @fake.llm_reads
  end

  test "lets one sync or rebuild work at a time" do
    Memory::Runtime.machine = machine = FakeRuntimeMachine.new
    digest = Memory::Sync.new.preview.digest

    Memory::Runtime::Lock.new(machine.data_dir, Memory::Sync::LOCK).hold do
      assert_equal [ 0, Memory::Corpus.new.documents.size ], sync.then { [ it.sent, it.pending ] }
      assert_equal I18n.t("memory.rebuild.busy"), refused { rebuild(digest) }
    end
    assert_operator sync.sent, :>, 0
  end

  test "counts what the bank has that Brain does not know, clears it with his yes, and is refused when it came after" do
    2.times { sync }
    mode "full"
    seen = Memory::Sync.new.then { it.preview(strangers: it.strangers) }
    assert_equal 0, seen.strangers
    @fake.banks["brain"][:documents]["alheio-1"] = { text: "De outro programa.", tags: [] }

    assert_equal I18n.t("memory.rebuild.stale"), refused { rebuild(seen.digest) }
    assert @fake.banks["brain"][:documents].key?("alheio-1")
    assert_equal 1, Memory::Sync.new.then { it.preview(strangers: it.strangers) }.strangers

    rebuild
    assert_equal memory_ids, @fake.banks["brain"][:documents].keys.sort
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  # An import, or a restore of another Brain: what that one said yes to is no yes to reading this one's.
  test "asks again for a Brain that took the place of one whose documents the LLM read" do
    read_by_llm
    Memory::Document.take_over(Memory::Document.order(:id).map { it.attributes.except("id").merge("signature" => "outra:full") }, another: true)
    2.times { sync }

    assert_empty @fake.llm_reads
    assert_equal I18n.t("memory.bank_reading.full", count: memory_ids.size), standing
  end

  test "is bound to the mode and to the cost he saw" do
    seen = Memory::Sync.new.preview.digest
    mode "full"
    assert_equal I18n.t("memory.rebuild.stale"), refused { rebuild(seen) }

    seen = Memory::Sync.new.preview.digest
    MemorySetup.current.update!(models: { "retain" => "gpt-6-luna-pro" })
    assert_equal I18n.t("memory.rebuild.stale"), refused { rebuild(seen) }

    Credential.find_by!(key: "memory.llm").destroy!
    assert_equal I18n.t("memory.rebuild.no_key"), refused { rebuild }
    assert_empty @fake.llm_reads
  end

  test "is bound to the price he saw, of the same LLM" do
    mode "full"
    seen = Memory::Sync.new.preview.digest
    dearer = Class.new(Hindsight::Provider) { def self.price(...) = super.then { it.with(input: it.input * 2) } }
    stub_const(self.class, :Dearer, dearer, exists: false) do
      provider = Data.define(:extension, :attributes).new(extension: "hindsight", attributes: { provider: "#{self.class}::Dearer" })
      assert_equal I18n.t("memory.rebuild.stale"), refused { acting_as(:owner) { Memory::Sync.new(provider:).rebuild(digest: seen) } }
    end
    assert_empty @fake.llm_reads
  end

  test "says nothing with memory off, and for a provider that reads one way only" do
    sync
    mode "full"
    without = Class.new { def self.check(*, **) = true }

    assert_equal [ 0, "embed", nil ], Memory::Reading.new(provider: without).then { [ it.behind, it.current, it.standing ] }
    assert_nil Memory::Reading.new(provider: without).settle
    extensions(:hindsight).update!(enabled: false)
    assert_nil standing
    extensions(:hindsight).update!(enabled: true)
    mode "none"
    assert_nil standing
  end

  test "says that the LLM was not tested while the bank keeps its texts whole" do
    mode "full"
    run = Data.define(:arguments).new(arguments: { "slot" => "llm" })
    assert_equal I18n.t("runs.kinds.memory_slot_test.skips.llm"), assert_raises(Run::Skipped) { Memory::SetupJobs.probe(run) }.message

    rebuild
    assert_equal I18n.t("runs.kinds.memory_slot_test.results.llm"), Memory::SetupJobs.probe(run)
  end

  # Brain 2's premises (state-of-memory.md §5.2), at US$ 0.10 and 0.50 a million: 4,000 characters are two chunks and 1,000 tokens.
  test "estimates the extraction and the consolidation, each at its own model's price" do
    mode "full"
    extraction = (1_000 + 2 * 2_500) * 0.10 + 2 * 1_600 * 0.50
    consolidation = 2 * 2_400 * 0.10 + 2 * 800 * 0.50
    assert_in_delta (extraction + consolidation) / 1_000_000, Memory::ReadingCost.new.of([ "a" * 4_000 ]), 1e-9

    MemorySetup.current.update!(models: { "consolidation" => "modelo-sem-preco" })
    assert_nil Memory::ReadingCost.new.of([ "a" ])
    assert_operator Memory::ReadingCost.new.of_pages(1), :>, 0
  end

  private
    def sync = Memory::Sync.new.run

    def rebuild(digest = Memory::Sync.new.then { it.preview(strangers: it.strangers) }.digest)
      acting_as(:owner) { Memory::Sync.new.rebuild(digest:) }
    end

    def refused(&) = assert_raises(Brain::Error::Validation, &).message

    def mode(name)
      acting_as(:owner) { MemorySetup.current.configure(mode: name, slots: name == "full" ? { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0513" } } : {}) } # secret-scan: allow
    end

    def read_by_llm
      mode "full"
      rebuild
      2.times { sync }
      @fake.llm_reads.clear
    end

    def write_one = acting_as(:owner) { decisions(:vespera_natal).update!(rationale: "Os padeiros passam a noite com as famílias, #{SecureRandom.hex(4)}.") }

    def standing = Memory::Reading.new.standing
    def settings = @fake.banks.dig("brain", :config)
    def memory_ids = Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:id).sort
    def rows = Memory::Document.order(:id).pluck(:document_id, :signature, :state)
end
