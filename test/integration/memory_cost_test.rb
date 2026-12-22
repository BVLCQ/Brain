require "test_helper"

# The cost of the month as a command (spec/03 `memory.cost`, P5-09) and as Memória's card: a read for every presence,
# the same reading each time, with nothing written in Brain and each call to the server listed in the egress register;
# its params are judged on both faces; the demo's own all-local state reads zero with no server to ask, and a server
# that does not answer never shows a number in its place.
class MemoryCostTest < ActionDispatch::IntegrationTest
  include McpCalls, MachineZone

  ANTHROPIC = "https://platform.claude.com/docs/en/about-claude/pricing"

  setup do
    BrainMcp::Endpoint.reset!
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })
    # Brain 2's decimal case, computed rather than read: 1.250.000 tokens in at 0,10 and 340.000 out at 0,50.
    @fake.record_llm_requests("brain", [
      { operation: "retain", scope: nil, model: "claude-haiku-5-5", status: "success", started_at: "2026-12-14T10:00:00+00:00", input_tokens: 1_250_000, output_tokens: 340_000 }
    ])
    travel_to Time.new(2026, 12, 21, 12, 0, 0, "-03:00")
  end

  test "answers the month's cost to the owner and to every token that may read, the same reading each time" do
    get dev_session_path
    get settings_memory_cost_path(format: :json)

    assert_response :success
    owner = response.parsed_body
    assert_equal [ "measured", "0.295", true, 1 ], owner["data"].values_at("state", "total", "complete", "calls")
    assert_equal [ "retain", "claude-haiku-5-5", "0.295", ANTHROPIC ], owner["data"]["rows"].sole.values_at("operation", "model", "cost").push(owner["data"]["rows"].sole.dig("price", "source"))
    assert_equal "O custo do mês até agora, pelo que o servidor registrou e pelos preços medidos de cada provedor.", owner["summary"]
    reset!

    %i[ read write relay unattended ].each do |kind|
      body, error = mcp_call("brain_memory", { action: "cost", params: {} }, token: mcp_token(kind))

      assert_not error, kind
      assert_equal owner["data"], body["data"], kind
    end
  end

  test "writes nothing in Brain, and lists each call to the server in the egress register" do
    get dev_session_path

    assert_no_difference -> { Event.count } do
      get settings_memory_cost_path(format: :json)
    end

    assert_response :success
    assert_equal [ [ "memory.server", "127.0.0.1", "local", true, "none" ] ],
      EgressEntry.where(purpose: "memory.server").distinct.pluck(:purpose, :host, :classification, :allowed, :payload_class)
  end

  test "serves the card as the page's frame, in the owner's words and numbers" do
    get dev_session_path
    get settings_memory_cost_path

    assert_response :success
    assert_no_broken_text
    assert_select "turbo-frame#memory_cost [data-cost-state=measured][data-cost-complete=true]", text: /US\$ 0,30.*dezembro de 2026 · 1 chamada/m
    assert_select "[data-cost-total]", text: "US$ 0,30"
    assert_select "tr[data-cost-row=llm][data-cost-priced=yes]" do
      assert_select "td", text: /extração.*LLM/m
      assert_select ".font-mono", text: "claude-haiku-5-5"
      assert_select ".text-muted", text: /US\$ 0,10 por milhão de entrada e US\$ 0,50 por milhão de saída, lido em 21\/12\/2026/
      assert_select "a[href=?][target=_blank][rel=noopener]", ANTHROPIC, text: "a página do provedor"
      assert_select "td.text-muted", text: "1.250.000 de entrada, 340.000 de saída"
      assert_select "td.whitespace-nowrap", text: "US$ 0,30"
    end
    assert_select "p.text-muted", text: "Sem teto: é só informação. Sai para LLM (anthropic)."

    get settings_memory_path
    assert_response :success
    assert_select "section[aria-labelledby=memory-cost] turbo-frame#memory_cost[src=?]", settings_memory_cost_path
    assert_select "h2#memory-cost", text: "Custo do mês"
  end

  test "judges the params on both faces, answering nothing else" do
    get dev_session_path
    get settings_memory_cost_path(format: :json), params: { extra: "1" }

    assert_response :bad_request
    assert_equal "extra", response.parsed_body.dig("error", "field")

    error = assert_raises(Brain::Error::Usage) { get settings_memory_cost_path, params: { extra: "1" } }
    assert_equal "extra", error.details[:field]

    body, error = mcp_call("brain_memory", { action: "cost", params: { extra: "1" } }, token: mcp_token(:read))
    assert error
    assert_equal "usage", body.dig("error", "code")
  end

  test "reads the demo's own state, all local, as zero without asking the server" do
    MemorySetup.current.update!(mode: "embed")
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)
    get dev_session_path

    get settings_memory_cost_path(format: :json)

    assert_response :success
    assert_equal [ "local", "0.0", true, [] ], response.parsed_body["data"].values_at("state", "total", "complete", "rows")
    get settings_memory_cost_path
    assert_select "turbo-frame#memory_cost [data-cost-state=local] [data-cost-total]", text: "US$ 0,00"
    assert_no_broken_text
  end

  test "says the server did not answer in the card, and shows a dash where the figure would be" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)
    get dev_session_path

    get settings_memory_cost_path

    assert_response :success
    assert_no_broken_text
    assert_select "turbo-frame#memory_cost [data-cost-state=unavailable]", text: /—.*O servidor de memória não respondeu: o custo do mês não foi lido\./m
    assert_select "[data-cost-total].text-muted", text: "—"
    # The month without a count of calls it could not read.
    assert_select "span.text-sm", text: "em dezembro de 2026"
    assert_no_match(/chamada/, response.body.scrub[/data-cost-meter.*<\/p>/m])
    assert_select "turbo-frame#memory_cost p.text-muted", text: "Sem teto: é só informação. Sai para LLM (anthropic)."
    assert_select "turbo-frame#memory_cost table", count: 0
  end

  test "words a row without a measured price as not estimated, and the total as partial" do
    @fake.record_llm_requests("brain", [
      { operation: "retain", scope: nil, model: "modelo-novo", status: "success", started_at: "2026-12-15T10:00:00+00:00", input_tokens: 10, output_tokens: 10 }
    ])
    get dev_session_path
    get settings_memory_cost_path

    assert_select "turbo-frame#memory_cost [data-cost-complete=false]" do
      assert_select "tr[data-cost-priced=no]", text: /modelo-novo.*sem preço medido para este modelo.*custo não estimado/m
      assert_select "p.text-sm", text: "Custo não estimado em 1 linha, sem preço medido: o total não é o custo inteiro do mês."
    end
  end

  test "reads Brain's own usage record first, and the decider's calls priced in it" do
    # The fold already holds the 14th; today's calls are the server's to answer. A call Brain made itself to
    # the hosted decider on the 16th is priced by the snapshot its row carries, and the register's entries of
    # calls stay where they belong: the audit log.
    Memory::Usage.create!(day: Date.new(2026, 12, 14), source: "server", kind: "llm", operation: "retain", model: "claude-haiku-5-5",
      calls: 4, input_tokens: 4_000, output_tokens: 2_000, recorded: "tokens", price_input: 0.1, price_output: 0.5,
      price_source: "https://platform.claude.com/docs/en/about-claude/pricing", price_measured_on: Date.new(2026, 12, 21))
    Memory::Usage.create!(day: Date.new(2026, 12, 16), source: "decider", kind: "decider", operation: "same_task", model: "gpt-6-luna",
      calls: 2, input_tokens: 1_900, output_tokens: 80, recorded: "tokens", price_input: 0.1, price_output: 0.5,
      price_source: "https://developers.openai.com/api/docs/pricing", price_measured_on: Date.new(2026, 12, 21))
    EgressEntry.create!(purpose: "memory.decider", host: "api.openai.com", classification: "remote", allowed: true,
      bytes_out: 120, payload_class: "owner_text", created_at: "2026-12-16T10:00:00+00:00")
    get dev_session_path

    get settings_memory_cost_path(format: :json)

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal "measured", data["state"]
    assert_equal %w[ llm decider ], data["rows"].map { it["kind"] }
    assert_equal [ 4, 2 ], data["rows"].map { it["calls"] }
    assert_equal %w[ 0.0014 0.0002 ], data["rows"].map { it["cost"] }
    assert_requested :get, %r{/banks/brain/llm-requests\?} do |request|
      URI.decode_www_form(request.uri.query).to_h["start_date"] == "2026-12-15T00:00:00-03:00"
    end

    get settings_memory_cost_path
    assert_select "turbo-frame#memory_cost tr[data-cost-row=decider][data-cost-priced=yes]"
    assert_select "turbo-frame#memory_cost [data-cost-total]", text: /US\$ 0,0016/
  end
end
