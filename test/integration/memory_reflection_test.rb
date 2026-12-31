require "test_helper"

# Reflect and the mental models as commands (P5-07, spec/03 `brain_memory`): reads for every presence in full mode,
# sync and refresh the owner's acts, every one JSON only; outside full mode each is refused before anything is sent.
class MemoryReflectionTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  setup do
    BrainMcp::Endpoint.reset!
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    MemorySetup.create!(mode: "full", mental_models: true)
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
  end

  test "reflects for the owner and for every token that may read, the same answer each time" do
    get dev_session_path
    get memory_reflection_path(format: :json), params: { question: "o forno a lenha foi conferido?" }
    assert_response :success
    owner = response.parsed_body["data"]
    reset!

    assert_equal [ "answered", "[memória]" ], owner.values_at("state", "label")
    %i[ read write relay unattended ].each do |kind|
      get memory_reflection_path(format: :json), params: { question: "o forno a lenha foi conferido?" }, headers: { "Authorization" => "Bearer #{mcp_token(kind)}" }
      assert_response :success, kind
      assert_equal owner, response.parsed_body["data"], kind
    end
  end

  test "refuses a reflect outside full mode as a validation, sending nothing" do
    MemorySetup.current.update!(mode: "embed", mental_models: false)

    assert_no_difference -> { EgressEntry.count } do
      body, error = mcp_call("brain_memory", { action: "reflect", params: { question: "o forno?" } }, token: mcp_token(:read))
      assert error
      assert_equal [ "validation", "mode" ], [ body.dig("error", "code"), body.dig("error", "field") ]
    end
  end

  test "judges the question like any param, and answers no page or other format" do
    token = mcp_token(:read)
    [ {}, { question: "x" * (Memory::QUESTION_MAX + 1) }, { question: "forno", extra: "1" } ].each do |params|
      body, error = mcp_call("brain_memory", { action: "reflect", params: }, token:)
      assert error, params.keys.inspect
      assert_equal "usage", body.dig("error", "code"), params.keys.inspect
    end

    get dev_session_path
    [ [ memory_reflection_path, { question: "o forno?" } ], [ memory_mental_models_path, {} ] ].each do |path, params|
      assert_no_difference -> { EgressEntry.count } do
        get path, params:, headers: { "Accept" => "*/*" }
      end
      assert_response :not_acceptable, path
    end
  end

  test "lets the owner sync and refresh through his relay, and lists and shows the pages to a read token" do
    relay = mcp_token(:relay)

    body, error = mcp_call("brain_memory", { action: "models_sync", params: {}, quote: "sincroniza os modelos mentais" }, token: relay)
    assert_not error, body.inspect
    assert_includes body.dig("data", "created"), "mm-proj-91"

    body, error = mcp_call("brain_memory", { action: "models_refresh", params: { ids: %w[ mm-proj-91 ] }, quote: "atualiza a reforma" }, token: relay)
    assert_not error, body.inspect
    assert_equal %w[ mm-proj-91 ], body.dig("data", "refreshed")

    read = mcp_token(:read)
    listed, = mcp_call("brain_memory", { action: "models_list", params: {} }, token: read)
    assert_includes listed.dig("data", "models").map { it["id"] }, "mm-proj-91"

    shown, error = mcp_call("brain_memory", { action: "model_show", params: { id: "mm-proj-91" } }, token: read)
    assert_not error, shown.inspect
    assert_equal [ "[memória]", true ], shown["data"].values_at("label", "written")
  end

  test "sends an agent alone to the gate for a sync, refuses an unattended run, and a read token a write" do
    { write: "gate_required", unattended: "forbidden_presence", read: "forbidden_presence" }.each do |kind, code|
      assert_no_difference -> { EgressEntry.count }, kind do
        body, error = mcp_call("brain_memory", { action: "models_sync", params: {} }, token: mcp_token(kind))
        assert error, kind
        assert_equal code, body.dig("error", "code"), kind
      end
    end
  end

  test "says a model Brain does not keep is not found" do
    body, error = mcp_call("brain_memory", { action: "model_show", params: { id: "mm-proj-404" } }, token: mcp_token(:read))

    assert error
    assert_equal "not_found", body.dig("error", "code")
  end

  test "lists reflect and the pages for a read token, and sync and refresh only for one that may write" do
    read = mcp_tools(token: mcp_token(:read)).find { it["name"] == "brain_memory" }.dig("inputSchema", "properties", "action", "enum")
    relay = mcp_tools(token: mcp_token(:relay)).find { it["name"] == "brain_memory" }.dig("inputSchema", "properties", "action", "enum")

    assert_includes read, "reflect"
    assert_empty read & %w[ models_sync models_refresh ]
    assert_includes relay, "models_sync"
    assert_includes relay, "models_refresh"
  end
end
