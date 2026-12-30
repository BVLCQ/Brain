require "test_helper"

# The four tiles of Memória (P5-10a, pick C of `cfg-memoria`): every number the model's, a tile with nothing to show
# saying so in words — memory off, no provider, nothing handed to the banks — and the server's state never promised
# from a file: "no ar" only when the health check was answered.
class Memory::OverviewTest < ActiveSupport::TestCase
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}

  test "names the mode and what it means" do
    overview = Memory::Overview.new(setup: MemorySetup.create!(mode: "embed"))

    assert_equal "embed", overview.mode.mode
    assert_equal I18n.t("embed", scope: "settings.memory.modes"), overview.mode.label
    assert_equal "nada sai: os vetores ficam nesta máquina (LM Studio, bge-m3)", overview.mode.detail
    outside = MemorySetup.new(mode: "embed", providers: { "embeddings" => "openai" })
    assert_match "sai texto desta máquina: para api.openai.com", Memory::Overview.new(setup: outside).mode.detail
  end

  test "counts what the banks hold from Brain's own record, and says so in words when there is none" do
    Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "a", state: "stored")
    Memory::Document.create!(bank: "memory", document_id: "SRC-0902", signature: "b", state: "failed")
    Memory::Document.create!(bank: "knowledge", document_id: "SRC-0905", signature: "c", state: "stored")

    documents = Memory::Overview.new.documents

    assert_equal 2, documents.total
    assert_equal({ "memory" => 1, "knowledge" => 1 }, documents.by_bank)
    assert_not documents.empty?

    Memory::Document.delete_all
    assert_predicate Memory::Overview.new.documents, :empty?, "a tile with nothing to show says so in words"
  end

  test "says the server is unprovided with no extension on, and off with memory off, asking nobody" do
    assert_equal I18n.t("configurations.memory.server.unprovided"), Memory::Overview.new.server.value
    assert_not Memory::Overview.new.asks_the_server?

    MemorySetup.create!(mode: "none")
    assert_equal I18n.t("configurations.memory.server.off"), Memory::Overview.new.server.value
    assert_not Memory::Overview.new.asks_the_server?
  end

  test "asks the health check when a provider is on: no ar when it answers, fora do ar when it does not" do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
    overview = Memory::Overview.new

    assert_equal I18n.t("configurations.memory.server.up"), overview.server.value
    assert overview.asks_the_server?

    stub_request(:any, SERVER).to_raise(Errno::ECONNREFUSED)
    assert_equal I18n.t("configurations.memory.server.down"), overview.server.value
  end

  test "reads the month's cost from the meter, and never shows a number where none could be read" do
    travel_to Time.new(2026, 12, 21, 12, 0, 0, "-03:00") do
      MemorySetup.create!(mode: "none")
      overview = Memory::Overview.new

      assert_equal BigDecimal(0), overview.cost.total
      assert_equal "off", overview.cost.state
    end
  end

  # P5-10b: the Bancos card's rows, from Brain's own record — the documents confirmed, the work not confirmed yet
  # (queued, waiting, failed), and when the last sync was.
  test "counts each bank's documents, pending work and last sync from its own record" do
    synced = 3.hours.ago.floor
    Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "a").confirm(now: synced)
    Memory::Document.create!(bank: "memory", document_id: "SRC-0902", signature: "d").confirm(now: synced - 2.days)
    Memory::Document.create!(bank: "memory", document_id: "DEC-0146", signature: "b")
    Memory::Document.create!(bank: "knowledge", document_id: "SRC-0905", signature: "c", state: "failed")

    banks = Memory::Overview.new.banks

    assert_equal 2, banks.fetch("memory").documents
    assert_equal 1, banks.fetch("memory").pending
    assert_equal synced, banks.fetch("memory").last_sync_at
    assert_not_predicate banks.fetch("memory"), :empty?

    assert_equal 0, banks.fetch("knowledge").documents
    assert_equal 1, banks.fetch("knowledge").pending
    assert_nil banks.fetch("knowledge").last_sync_at
  end

  test "says an empty bank is empty" do
    assert_empty Memory::Document.all
    assert_predicate Memory::Overview.new.banks.fetch("memory"), :empty?
  end
end
