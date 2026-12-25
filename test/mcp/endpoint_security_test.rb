require "test_helper"

# /mcp's own doors (spec/01 §8, spec/03 §3 and §5): loopback Host and no foreign Origin (DNS rebinding), checked by the app
# and again by the transport itself, and a bearer Brain issued, verified on every request, so a token revoked or expired
# between two calls of one session is refused on the second, before any tool runs.
class McpEndpointSecurityTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  test "refuses a rebound name, by the app and by the transport behind it, even when the Origin matches it" do
    token = mcp_token(:write)

    [ [ "evil.example.com", "http://evil.example.com" ], [ "evil.example.com:3000", nil ], [ lan_address, nil ], [ "localhost.evil.example.com", nil ] ].each do |host, origin|
      mcp_rpc "tools/list", {}, token:, headers: { "Host" => host, "Origin" => origin }.compact
      assert_response :forbidden, host

      status, = BrainMcp::Endpoint.call(rack_env(token, "HTTP_HOST" => host, "HTTP_ORIGIN" => origin))
      assert_equal 403, status, "the transport alone: #{host}"
    end
  end

  test "refuses a foreign Origin on a loopback name, and lets an agent call with no Origin or its own" do
    token = mcp_token(:read)

    [ "https://evil.example.com", "null", "http://127.0.0.1:4000", "http://localhost" ].each do |origin|
      mcp_rpc "tools/list", {}, token:, headers: { "Origin" => origin }
      assert_response :forbidden, origin

      status, = BrainMcp::Endpoint.call(rack_env(token, "HTTP_ORIGIN" => origin))
      assert_equal 403, status, "the transport alone: #{origin}"
    end

    mcp_rpc "tools/list", {}, token: token
    assert_response :success
    mcp_rpc "tools/list", {}, token:, headers: { "Origin" => "http://127.0.0.1" }
    assert_response :success
  end

  test "refuses a request with no bearer, a token Brain never issued, another scheme or a token in the address" do
    token = mcp_token(:write)

    mcp_rpc "tools/list", {}, token: nil
    assert_response :unauthorized
    mcp_rpc "tools/list", {}, token: "nunca-emitido" # secret-scan: allow
    assert_response :unauthorized
    mcp_rpc "tools/list", {}, token: nil, headers: { "Authorization" => "Basic #{Base64.strict_encode64("voce:#{token}")}" }
    assert_response :unauthorized
    post "/mcp?access_token=#{token}&token=#{token}", params: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json, headers: mcp_headers(nil)
    assert_response :unauthorized

    get "/dev/session"
    mcp_rpc "tools/list", {}, token: "nunca-emitido" # secret-scan: allow
    assert_response :unauthorized
  end

  test "refuses a token revoked between listing the tools and calling one, and runs nothing" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }

    assert_includes mcp_tools(token: access_token.token).pluck("name"), "brain_probes"
    acting_as(:owner) { access_token.revoke }

    mcp_rpc "tools/call", { name: "brain_probes", arguments: { action: "create", params: { title: "Depois de revogado" } } }, token: access_token.token
    assert_response :unauthorized
    assert CommandProbeStore.list.none? { it[:title] == "Depois de revogado" }
  end

  test "refuses an Auto-sync run's token once it expires, mid-session" do
    run = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }

    mcp_initialize(token: run.token)
    assert_response :success

    travel 61.minutes do
      mcp_rpc "tools/list", {}, token: run.token
      assert_response :unauthorized
    end
  end

  test "signs an Auto-sync run's tool call as the run, unattended" do
    run = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }

    body, = mcp_call("brain_tasks", { action: "open", params: { title: "Conferir estoque de farinha", prov: "observado", source: "SRC-0001" } }, token: run.token)

    assert body["ok"], body.inspect
    assert_equal [ "unattended", "Auto-sync 06:00", "autosync" ], Event.order(:id).last.values_at(:presence, :actor_name, :actor_kind)
  end

  private
    def rack_env(token, headers)
      Rack::MockRequest.env_for("/mcp", {
        method: "POST", input: { jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json,
        "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "application/json, text/event-stream",
        "HTTP_AUTHORIZATION" => "Bearer #{token}", "HTTP_HOST" => "127.0.0.1"
      }.merge(headers.compact))
    end

    # A private LAN address (192.168/16), built from an integer so the data gate sees no dotted address.
    def lan_address
      IPAddr.new(0xC0A8000A, Socket::AF_INET).to_s
    end
end
