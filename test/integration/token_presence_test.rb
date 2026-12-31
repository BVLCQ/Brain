require "test_helper"

# The presence table's rows for the API with the tokens Brain really issues (spec/03 §3 and §7, P4-01, D-06, D-10, F-04,
# L-02): an AccessToken from the owner's session or the system's Auto-sync run, never a test override, through the real
# authentication, by the JSON face and by /mcp. Each row says the voice the request spoke with, or the refusal; how the
# call came in (`via`); and the name the request's events carry. Then revocation and expiry: a token stops on its next
# request, an open MCP session's included, whatever cookie rides beside it.
class TokenPresenceTest < ActionDispatch::IntegrationTest
  include CommandFixtures, TestExtension

  setup { let_agents_bring_all(*ASKING) }

  QUOTE = "ok"

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  # Who calls, with a real token: its scopes and presence, and whether it quotes the owner.
  CALLERS = {
    "the owner" => { owner: true },
    "a read token" => { scopes: %w[ read ] },
    "a write token" => { scopes: %w[ read write ] },
    "a write token, quoting" => { scopes: %w[ read write ], quote: true },
    "a relay token, quoting the owner" => { scopes: %w[ read write relay ], quote: true },
    "a relay token, quoting nothing" => { scopes: %w[ read write relay ] },
    "a relay token that may not write, quoting" => { scopes: %w[ read relay ], quote: true },
    "an Auto-sync run's token" => { run: true }
  }.freeze

  # kind => caller => the voice it spoke with, or the refusal's code. A read carries no body, so no quote: it is the agent's.
  ROWS = {
    "read" => {
      "the owner" => "owner", "a read token" => "agent", "a write token" => "agent", "a write token, quoting" => "agent",
      "a relay token, quoting the owner" => "agent", "a relay token, quoting nothing" => "agent",
      "a relay token that may not write, quoting" => "agent", "an Auto-sync run's token" => "unattended"
    },
    "fact" => {
      "the owner" => "owner", "a read token" => "forbidden_presence", "a write token" => "agent", "a write token, quoting" => "agent",
      "a relay token, quoting the owner" => "relay", "a relay token, quoting nothing" => "agent",
      "a relay token that may not write, quoting" => "forbidden_presence", "an Auto-sync run's token" => "unattended"
    },
    # The concern lets a hard-signal cell through to the model, which judges the evidence (CommandPresenceTest).
    "autonomous" => {
      "the owner" => "owner", "a read token" => "forbidden_presence", "a write token" => "agent", "a write token, quoting" => "agent",
      "a relay token, quoting the owner" => "relay", "a relay token, quoting nothing" => "agent",
      "a relay token that may not write, quoting" => "forbidden_presence", "an Auto-sync run's token" => "unattended"
    },
    "owner_act" => {
      "the owner" => "owner", "a read token" => "forbidden_presence", "a write token" => "agent", "a write token, quoting" => "agent",
      "a relay token, quoting the owner" => "relay", "a relay token, quoting nothing" => "agent",
      "a relay token that may not write, quoting" => "forbidden_presence", "an Auto-sync run's token" => "forbidden_presence"
    },
    "door" => {
      "the owner" => "owner", "a read token" => "forbidden_presence", "a write token" => "gate_required",
      "a write token, quoting" => "gate_required", "a relay token, quoting the owner" => "relay",
      "a relay token, quoting nothing" => "gate_required", "a relay token that may not write, quoting" => "forbidden_presence",
      "an Auto-sync run's token" => "forbidden_presence"
    },
    "approval" => {
      "the owner" => "owner", "a read token" => "forbidden_presence", "a write token" => "gate_required",
      "a write token, quoting" => "gate_required", "a relay token, quoting the owner" => "relay",
      "a relay token, quoting nothing" => "gate_required", "a relay token that may not write, quoting" => "forbidden_presence",
      "an Auto-sync run's token" => "forbidden_presence"
    }
  }.freeze

  ACTIONS = { "read" => :get, "fact" => :post, "autonomous" => :post, "owner_act" => :post, "door" => :post, "approval" => :post }.freeze

  ROWS.each do |kind, callers|
    callers.each do |caller_name, expected|
      test "answers #{expected} to #{caller_name} calling a #{kind} command" do
        caller = CALLERS.fetch(caller_name)
        token = token_for(caller)

        draw_command_fixtures do
          call kind, caller, token

          if expected.in?(Autonomy::Policy::VOICES)
            assert_response :success
            assert_equal [ expected, caller[:owner] ? "ui" : "cli", (signer_of(caller) unless caller[:owner]), (QUOTE if expected == "relay") ],
              response.parsed_body["data"].values_at("voice", "via", "signer", "quote")
          else
            assert_response Brain::Error.for(expected).status
            assert_equal expected, response.parsed_body.dig("error", "code")
          end
        end
      end
    end
  end

  test "speaks as the token, never as the owner's cookie beside it" do
    token = token_for(scopes: %w[ read write ])
    get dev_session_path

    draw_command_fixtures do
      post "/fixtures/owner_act.json", params: {}.to_json, headers: json_headers(token)

      assert_equal [ "agent", "cli", "Codex" ], response.parsed_body["data"].values_at("voice", "via", "signer")
    end
  end

  test "records a relayed owner act with the owner's words, how they came in and who relayed them" do
    turn_on_test_extension
    token = acting_as(:owner) { AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read write relay ]) }.token

    post "/batches/discard.json", params: { code: "BATCH-0001", quote: QUOTE }.to_json, headers: json_headers(token).merge("X-Brain-Via" => "mcp")
    assert_response :success
    by_cli = Event.where(action: "batch_discarded").sole
    assert_equal [ "agent", QUOTE, "cli" ], [ by_cli.presence, by_cli.quote, by_cli.particulars["via"] ]

    result = BrainMcp::InternalDispatch.call(method: :post, path: "/batches/discard.json", token:, params: { code: "BATCH-0002", quote: QUOTE })
    assert_equal 200, result[:status], result[:body].inspect
    by_mcp = Event.where(action: "batch_discarded").order(:id).last
    assert_equal [ QUOTE, "mcp" ], [ by_mcp.quote, by_mcp.particulars["via"] ]
  end

  test "signs a token's requests with its harness's slug" do
    token = acting_as(:owner) { AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read write ]) }.token

    draw_command_fixtures do
      post "/fixtures/fact.json", params: { name: "x" }.to_json, headers: json_headers(token)

      assert_equal "claude-code", response.parsed_body.dig("data", "signer")
    end
  end

  test "lets no token's read write, whatever the action tries, while the owner's read is his own" do
    draw_command_fixtures do
      [ token_for(scopes: %w[ read write relay ]), token_for(run: true) ].each do |token|
        get "/fixtures/read_writes.json", headers: bearer(token)
        assert_equal false, response.parsed_body.dig("data", "wrote")
      end

      get "/dev/session"
      get "/fixtures/read_writes.json"
      assert_equal true, response.parsed_body.dig("data", "wrote")
    end
  end

  # --- revocation and expiry ----------------------------------------------------------------------------------------

  test "refuses a revoked token on its next request, with the owner's cookie beside it or not" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }

    get commands_path(format: :json), headers: bearer(access_token.token)
    assert_response :success

    acting_as(:owner) { access_token.revoke }

    get commands_path(format: :json), headers: bearer(access_token.token)
    assert_unauthorized

    get dev_session_path
    post command_probes_path(format: :json), params: { title: "Conferir o forno" }.to_json, headers: json_headers(access_token.token)
    assert_unauthorized
  end

  test "refuses a revoked token inside an open MCP session" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }

    mcp_rpc "initialize", { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "codex", version: "1" } }, access_token.token
    assert_response :success
    mcp_rpc "tools/call", { name: "brain_probes", arguments: { action: "create", params: { title: "Separar o fermento" } } }, access_token.token
    assert_response :success
    created = JSON.parse(response.parsed_body.dig("result", "content", 0, "text"))
    assert_equal "mcp", created.dig("data", "via")

    acting_as(:owner) { access_token.revoke }

    mcp_rpc "tools/call", { name: "brain_probes", arguments: { action: "create", params: { title: "Depois de revogado" } } }, access_token.token
    assert_response :unauthorized
    assert_not CommandProbeStore.list.any? { it[:title] == "Depois de revogado" }
  end

  test "refuses an Auto-sync run's token once it expires, and once the run revokes it" do
    expiring = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }
    ended = acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 07:00", expires_at: 1.hour.from_now) }

    get commands_path(format: :json), headers: bearer(expiring.token)
    assert_response :success

    acting_as(:system) { ended.revoke }
    get commands_path(format: :json), headers: bearer(ended.token)
    assert_unauthorized

    travel 61.minutes do
      get commands_path(format: :json), headers: bearer(expiring.token)
      assert_unauthorized
    end
  end

  test "refuses a token Brain never issued, and a token that is only its digest" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }

    [ "nunca-emitido", access_token.token_digest, "#{access_token.token}x", access_token.token.swapcase ].each do |token|
      get commands_path(format: :json), headers: bearer(token)
      assert_unauthorized
    end
  end

  test "takes no token from the address" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }

    get commands_path(format: :json, access_token: access_token.token, token: access_token.token)
    assert_unauthorized
  end

  private
    def token_for(caller)
      if caller[:run]
        acting_as(:system) { AccessToken.issue_run(name: "Auto-sync 06:00", expires_at: 1.hour.from_now) }.token
      elsif caller[:scopes]
        acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: caller[:scopes]) }.token
      end
    end

    def signer_of(caller)
      caller[:run] ? "Auto-sync 06:00" : "Codex"
    end

    def call(kind, caller, token)
      verb = ACTIONS.fetch(kind)
      path = "/fixtures/#{kind == "read" ? "read" : kind}.json"
      body = { name: "x" }.slice(*(kind == "fact" ? [ :name ] : [])).merge(caller[:quote] ? { quote: QUOTE } : {})

      if caller[:owner]
        get "/dev/session"
        process verb, path, **(verb == :get ? {} : { params: body.to_json, headers: { "Content-Type" => "application/json" } })
      else
        process verb, path, params: (body.to_json unless verb == :get), headers: json_headers(token)
      end
    end

    def mcp_rpc(method, params, token)
      post "/mcp", params: { jsonrpc: "2.0", id: 1, method:, params: }.to_json,
        headers: bearer(token).merge("Content-Type" => "application/json", "Accept" => "application/json, text/event-stream")
    end

    def json_headers(token)
      bearer(token).merge("Content-Type" => "application/json")
    end

    def bearer(token)
      { "Authorization" => "Bearer #{token}" }
    end

    def assert_unauthorized
      assert_response :unauthorized
      assert_equal "unauthorized", response.parsed_body.dig("error", "code")
    end
end
