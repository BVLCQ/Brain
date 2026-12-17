# Calls to /mcp the way an agent makes them (spec/03 §5): one JSON-RPC message per POST, with a bearer token Brain really
# issued (AccessToken), from the owner's session or an Auto-sync run's.
module McpCalls
  PROTOCOL = "2025-03-26"

  # A real token of each kind a connection can hold, plus an Auto-sync run's.
  def mcp_token(kind)
    case kind
    when :unattended then acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }.token
    when :read then acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }.token
    when :write then acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token
    when :relay then acting_as(:owner) { AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read write relay ]) }.token
    else raise ArgumentError, kind.to_s
    end
  end

  def mcp_rpc(method, params = {}, token:, id: 1, headers: {})
    post "/mcp", params: { jsonrpc: "2.0", id:, method:, params: }.to_json, headers: mcp_headers(token).merge(headers)
  end

  def mcp_headers(token)
    { "Content-Type" => "application/json", "Accept" => "application/json, text/event-stream" }.tap do |headers|
      headers["Authorization"] = "Bearer #{token}" if token
    end
  end

  def mcp_initialize(token:)
    mcp_rpc "initialize", { protocolVersion: PROTOCOL, capabilities: {}, clientInfo: { name: "codex", version: "1" } }, token: token
  end

  # The tools the token sees, as tools/list gives them.
  def mcp_tools(token:)
    mcp_rpc "tools/list", {}, token:, id: 2
    assert_response :success
    response.parsed_body.dig("result", "tools")
  end

  # A tool call's result: the envelope the tool answered, and whether the tool said it is an error.
  def mcp_call(tool, arguments, token:)
    mcp_rpc "tools/call", { name: tool, arguments: }, token:, id: 3
    assert_response :success
    result = response.parsed_body.fetch("result") { flunk "no result: #{response.body}" }

    [ JSON.parse(result.dig("content", 0, "text")), result["isError"] ]
  end
end
