require "test_helper"

# Full mode on the Memória screen (P5-13, the owner's pick C of cfg-memoria): what the bank holds while his yes is missing, the
# rebuild's words before it, and the switch of the mental models.
class MemoryFullModeTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  setup do
    BrainMcp::Endpoint.reset!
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
    assert_match I18n.t("configurations.memory_rebuilds.gates.when"), CGI.unescapeHTML(response.body)
    assert_no_match "O efeito fica dentro do Brain", CGI.unescapeHTML(response.body)
    assert_empty @fake.llm_reads
  end

  test "names the LLM he says yes to, and says before it that what comes after is read and paid too, and what is deleted" do
    2.times { Memory::Sync.new.run }
    2.times { @fake.banks["brain"][:documents]["alheio-#{it}"] = { text: "De outro programa.", tags: [] } }
    full
    get dev_session_path
    lines = [ I18n.t("memory.agreement.from_then_on"), I18n.t("configurations.memory_rebuilds.gates.strangers", count: 2) ]
    get settings_memory_rebuild_path
    [ *lines, /O modelo de IA que lê é .*anthropic · claude-/ ].each { assert_match it, CGI.unescapeHTML(response.body) }

    post settings_memory_rebuild_path, params: { digest: Memory::Sync.new.then { it.preview(strangers: it.strangers) }.digest }
    assert_select "dialog#gate-dialog [data-gate-preview]" do
      lines.each { |line| assert_select "li", text: line }
      assert_select "li", text: /O modelo de IA que lê é .*anthropic · claude-/
    end

    MemorySetup.current.update!(providers: { "llm" => "custom" }, base_urls: { "llm" => "http://127.0.0.1:11434/v1" }, models: { "default" => "modelo-demo" })
    get settings_memory_rebuild_path
    assert_match I18n.t("memory.agreement.from_then_on_here"), CGI.unescapeHTML(response.body)
    assert_no_match "é paga com a sua chave", CGI.unescapeHTML(response.body)
    MemorySetup.current.update!(mode: "embed", base_urls: {}, providers: {})
    get settings_memory_rebuild_path
    assert_no_match "O modelo de IA que lê", CGI.unescapeHTML(response.body)
  end

  test "says that Refletir and the pages do not wait for that yes, and a reflection before it does ask the LLM" do
    2.times { Memory::Sync.new.run }
    full
    %w[ first changed full.other ].each { assert_match "Refletir e os modelos mentais não esperam esse sim", I18n.t("memory.bank_reading.#{it}", count: 2, before: "", now: "") }
    assert_equal "answered", acting_as(:agent) { Memory::Reflection.new("como está o forno?") }.state
    assert_requested :post, /reflect/
    assert_equal Memory::Reading::WHOLE, Memory::Reading.new.current
  end

  test "shows the switch only in full mode with the memory on, off until he turns it on, with what it costs" do
    get dev_session_path
    get settings_memory_path
    assert_select "[data-mental-models]", 0

    full
    get settings_memory_path
    assert_select "[data-mental-models=off] button[role=switch][aria-checked=false][aria-keyshortcuts=m]"
    count = Memory::MentalModels.new.catalog.size
    assert_select "[data-mental-models-cost]", text: /Hoje seriam #{count} páginas; escrever todas uma vez custa cerca de US\$ \d+,\d{2}/

    MemorySetup.current.update!(models: { "mental_models" => "modelo-sem-preco" })
    get settings_memory_path
    assert_select "[data-mental-models-cost]", text: /não foi estimado/

    extensions(:hindsight).update!(enabled: false)
    get settings_memory_path
    assert_select "[data-mental-models]", 0
  end

  test "opens the sync and the refresh with the switch, spending nothing by itself, and closes them with it" do
    full
    get dev_session_path
    assert_raises(Brain::Error::Validation) { as_owner { Memory::MentalModels.new.sync } }

    WebMock.reset_executed_requests!
    turn "true"
    assert_match "Modelos mentais ligados", response.body
    assert_select "[data-mental-models=on] button[role=switch][aria-checked=true]"
    assert_not_requested :post, /mental-models/

    as_owner { Memory::MentalModels.new.sync }
    as_owner { Memory::MentalModels.new.refresh }
    get person_path("marina-demo")
    assert_select "[data-reading]", text: /Leitura atual/

    Credential.find_by!(key: "memory.llm").destroy!
    turn "false"
    assert_match "As já escritas continuam aparecendo", response.body
    assert_raises(Brain::Error::Validation) { as_owner { Memory::MentalModels.new.refresh } }
    get person_path("marina-demo")
    assert_select "[data-reading]"
  end

  test "turns the switch off as he leaves full mode, and says what happens to the pages" do
    full
    get dev_session_path
    turn "true"
    as_owner { Memory::MentalModels.new.sync }
    pages = @fake.banks.dig("brain", :mental_models)&.size

    patch settings_memory_mode_path, params: { mode: "embed" }
    follow_redirect!
    assert_match "Os modelos mentais foram desligados", response.body
    assert_not MemorySetup.current.mental_models
    assert_equal pages, @fake.banks.dig("brain", :mental_models)&.size, "the pages stay on the server"
    get person_path("marina-demo")
    assert_select "[data-reading]", 0

    patch settings_memory_mode_path, params: { mode: "none" }
    follow_redirect!
    assert_no_match "Os modelos mentais foram desligados", response.body
  end

  test "refuses the switch outside full mode, and to who is not him; an agent only repeats his words" do
    get dev_session_path
    patch settings_memory_mental_models_path(format: :json), params: { enabled: true }, as: :json
    assert_response :unprocessable_content
    assert_not MemorySetup.current.mental_models
    reset!
    full

    %i[ read write unattended ].each do |kind|
      patch settings_memory_mental_models_path(format: :json), params: { enabled: true }, as: :json, headers: { "Authorization" => "Bearer #{mcp_token(kind)}" }
      assert_response :forbidden, kind
    end
    assert_not MemorySetup.current.mental_models

    body, error = mcp_call("brain_memory", { action: "mental_models_set", params: { enabled: true }, quote: "Pode ligar os modelos mentais" }, token: mcp_token(:relay))
    assert_not error, body.inspect
    assert MemorySetup.current.mental_models
  end

  private
    def as_owner(&) = acting_as(:owner, &)

    def full
      as_owner { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0521" } }) } # secret-scan: allow
    end

    def turn(value)
      patch settings_memory_mental_models_path, params: { enabled: value }
      assert_redirected_to settings_memory_path
      follow_redirect!
    end
end
