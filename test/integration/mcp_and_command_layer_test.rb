require "test_helper"

class McpAndCommandLayerTest < ActionDispatch::IntegrationTest
  WRITE_TOKEN = "p0-write-probe-token"
  READ_TOKEN = "p0-read-probe-token"

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  # brain_health (B-07, spec/03 §5): Saúde's checks through the same controller action as the page and the CLI.
  test "reads Saúde's checks through brain_health with a read token" do
    with_probe_tokens do
      mcp_rpc("tools/call", { name: "brain_health", arguments: { action: "checks" } }, id: 6, token: READ_TOKEN)

      assert_response :success
      result = JSON.parse(response.body).fetch("result")
      assert_not result["isError"]
      payload = JSON.parse(result.dig("content", 0, "text"))
      assert payload["ok"]
      assert_equal Health::Checks.all.map(&:check), payload.dig("data", "checks").map { it["check"] }
      assert payload.dig("data", "checks").all? { it.key?("level") && it.key?("cause") && it.key?("checked_at") }
    end
  end

  def with_probe_tokens(&block)
    Brain::BearerAuth.with_tokens(
      WRITE_TOKEN => { client_id: "agent-write", scopes: %w[read write] },
      READ_TOKEN => { client_id: "agent-read", scopes: %w[read] },
      &block
    )
  end

  def mcp_headers(token: WRITE_TOKEN, host: "127.0.0.1", origin: nil)
    headers = {
      "Host" => host,
      "Content-Type" => "application/json",
      "Accept" => "application/json, text/event-stream"
    }
    headers["Authorization"] = "Bearer #{token}" if token
    headers["Origin"] = origin if origin
    headers
  end

  def mcp_rpc(method, params = {}, id: 1, token: WRITE_TOKEN, host: "127.0.0.1", origin: nil)
    payload = { jsonrpc: "2.0", id: id, method: method, params: params }
    post "/mcp", params: JSON.generate(payload), headers: mcp_headers(token: token, host: host, origin: origin)
  end

  test "serves HTML and JSON from the same controller action" do
    with_probe_tokens do
      get "/dev/session"
      get "/command_probes"
      assert_response :success
      assert_equal "CommandProbesController#index", response.headers["X-Brain-Controller"]
      assert_includes response.body, "Conferir o forno"

      post "/command_probes", params: { command_probe: { title: "Assar pão italiano", note: "Forno a 230C" } }
      assert_redirected_to command_probes_path
      assert_equal "CommandProbesController#create", response.headers["X-Brain-Controller"]

      get "/command_probes.json", headers: { "Authorization" => "Bearer #{WRITE_TOKEN}" }
      assert_response :success
      body = JSON.parse(response.body)
      assert body["ok"]
      assert_equal 3, body.dig("data", "count")
      assert_equal "ui", body.dig("data", "items").last["via"]
    end
  end

  test "enforces bearer auth and write scope on JSON controller actions" do
    with_probe_tokens do
      get "/command_probes.json"
      assert_response :unauthorized
      assert_equal "unauthorized", JSON.parse(response.body).dig("error", "code")

      post "/command_probes.json",
        params: JSON.generate({ command_probe: { title: "Bloqueado" } }),
        headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{READ_TOKEN}" }
      assert_response :forbidden
      assert_equal "forbidden_presence", JSON.parse(response.body).dig("error", "code")

      post "/command_probes.json",
        params: JSON.generate({ command_probe: { title: "   " } }),
        headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{WRITE_TOKEN}" }
      assert_response :unprocessable_entity
      assert_equal "validation", JSON.parse(response.body).dig("error", "code")
    end
  end

  test "enforces Host, Origin and bearer checks on stateless /mcp" do
    with_probe_tokens do
      mcp_rpc("initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "probe", version: "1" } }, host: "evil.example.com")
      assert_response :forbidden

      mcp_rpc("initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "probe", version: "1" } }, origin: "https://evil.example.com")
      assert_response :forbidden

      mcp_rpc("initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "probe", version: "1" } }, token: nil)
      assert_response :unauthorized

      mcp_rpc("initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "probe", version: "1" } }, token: "wrong-token") # secret-scan: allow
      assert_response :unauthorized
    end
  end

  test "dispatches MCP read and write tools internally to CommandProbesController" do
    with_probe_tokens do
      mcp_rpc("initialize", {
        protocolVersion: "2025-03-26",
        capabilities: {},
        clientInfo: { name: "probe-client", version: "1.0" }
      })
      assert_response :success
      assert_nil response.headers["Mcp-Session-Id"]
      init = JSON.parse(response.body)
      assert_equal Brain::Constants::MCP_SERVER_NAME, init.dig("result", "serverInfo", "name")

      mcp_rpc("tools/list", {}, id: 2)
      assert_response :success
      tools = JSON.parse(response.body).dig("result", "tools").index_by { it["name"] }
      assert_equal %w[ describe create list ], tools["brain_probes"].dig("inputSchema", "properties", "action", "enum")
      assert_equal [ false, true ], tools.values_at("brain_probes", "brain_overview").map { it.dig("annotations", "readOnlyHint") }

      mcp_rpc("tools/call", { name: "brain_probes", arguments: { action: "list" } }, id: 3)
      assert_response :success
      list_payload = JSON.parse(JSON.parse(response.body).dig("result", "content", 0, "text"))
      assert_equal 2, list_payload.dig("data", "count")

      mcp_rpc("tools/call", {
        name: "brain_probes",
        arguments: { action: "create", params: { title: "Separar fermento natural", note: "Confirmado com marina-demo" } }
      }, id: 4)
      assert_response :success
      create_result = JSON.parse(response.body).fetch("result")
      refute create_result["isError"]
      created = JSON.parse(create_result.dig("content", 0, "text"))
      assert created["ok"]
      assert_equal "PROBE-0003", created.dig("data", "code")
      assert_equal "mcp", created.dig("data", "via")

      # Read-only token is rejected by the same controller before_action
      mcp_rpc("tools/call", {
        name: "brain_probes",
        arguments: { action: "create", params: { title: "Sem permissão" } }
      }, id: 5, token: READ_TOKEN)
      assert_response :success
      denied_result = JSON.parse(response.body).fetch("result")
      assert denied_result["isError"]
      denied = JSON.parse(denied_result.dig("content", 0, "text"))
      assert_equal "forbidden_presence", denied.dig("error", "code")

      # HTML reflects the MCP write immediately
      get "/dev/session"
      get "/command_probes"
      assert_response :success
      assert_includes response.body, "Separar fermento natural"
    end
  end
end
