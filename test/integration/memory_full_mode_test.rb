require "test_helper"

# Full mode on the Memória screen (P5-13, the owner's pick C of cfg-memoria): what the bank holds while his yes is missing, the
# rebuild's words before it.
class MemoryFullModeTest < ActionDispatch::IntegrationTest
  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
  end

  test "says after the change of mode what has to be sent again, on the notice, the card and the JSON" do
    get dev_session_path
    2.times { Memory::Sync.new.run }
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-demo-0520" } # secret-scan: allow
    follow_redirect!
    words = I18n.t("memory.bank_reading.full", count: Memory::Document.where(bank: "memory").count)
    assert_match I18n.t("memory.bank_reading.in_short.full"), CGI.unescapeHTML(response.body)
    assert_select "[data-memory-reading]", text: words
    get settings_memory_banks_path(format: :json)
    assert_equal words, response.parsed_body.dig("data", "reading")
  end

  test "shows, before his yes, how the documents are read, where they go, the cost and what it leaves out, on the page and on the gate" do
    full
    get dev_session_path
    get settings_memory_rebuild_path
    preview = Memory::Sync.new.preview
    lines = [ I18n.t("configurations.memory_rebuilds.gates.reads_full"), I18n.t("configurations.memory_rebuilds.gates.leaves_llm"), I18n.t("memory.rebuild.cost_covers"), preview.cost_label ]
    lines.each { assert_match it, CGI.unescapeHTML(response.body) }
    assert_match "anthropic", response.body

    assert_no_difference -> { Run.count } do
      post settings_memory_rebuild_path, params: { digest: preview.digest }
    end
    assert_response :unprocessable_content
    lines.each { assert_match it, CGI.unescapeHTML(response.body) }
    assert_empty @fake.llm_reads
  end

  private
    def as_owner(&) = acting_as(:owner, &)

    def full
      as_owner { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0521" } }) } # secret-scan: allow
    end
end
