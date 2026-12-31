require "test_helper"

# How often a token may call (spec/01 §8, Paced): the door is shut to a loop, never to an honest agent's burst nor to the owner.
class PaceTest < ActionDispatch::IntegrationTest
  include McpCalls, DiskFixtures

  setup { @token = mcp_token(:write) }

  test "answers every one of a whole burst at /mcp, refuses the next in the protocol's shape, and answers again a minute later" do
    freeze_time do
      statuses = Paced::CALLS.times.map { ping }
      assert_equal({ 200 => Paced::CALLS }, statuses.tally)

      assert_equal 429, ping
      assert_equal "60", response.headers["Retry-After"]
      assert_equal "application/json", response.media_type
      assert_equal({ "jsonrpc" => "2.0", "id" => nil, "error" => { "code" => -32_000, "message" => I18n.t("brain.errors.too_many_requests"),
        "data" => { "status" => 429, "retry_after" => 60 } } }, response.parsed_body)

      travel 59.seconds
      assert_equal 429, ping
      travel 1.second
      assert_equal 200, ping, "whoever waits what Retry-After says is answered"
    end
  end

  test "counts a token's calls on both of its doors together, and never a tool's inner request twice" do
    spend @token, Paced::CALLS - 3

    envelope, = mcp_call("brain_probes", { action: "list" }, token: @token)
    assert envelope["ok"], envelope.inspect
    assert_equal 200, list
    assert_equal 200, ping
    assert_equal 429, ping
    assert_equal 429, list
  end

  test "refuses the commands' JSON face in the envelope, before the act and with nothing written" do
    ping # which notes the token's use, once in five minutes
    spend @token, Paced::CALLS

    before = [ Event.count, EgressEntry.count, CommandProbeStore.list.size, AccessToken.find_by!(token_digest: AccessToken.digest(@token)).attributes ]
    with_forgery_protection do
      post command_probes_path(format: :json), params: { title: "Assar a broa" }.to_json, headers: json(@token)
    end

    assert_response :too_many_requests
    assert_equal "60", response.headers["Retry-After"]
    assert_equal({ "ok" => false, "error" => { "code" => "too_many_requests", "message" => I18n.t("brain.errors.too_many_requests"), "retry_after" => 60 } }, response.parsed_body)
    with_forgery_protection do
      post setup_answers_path(format: :json), params: "{}", headers: json(@token)
      assert_response :too_many_requests, "before the form's token is looked at, on a page that is no agent's too"
    end
    assert_equal before, [ Event.count, EgressEntry.count, CommandProbeStore.list.size, AccessToken.find_by!(token_digest: AccessToken.digest(@token)).attributes ]
  end

  test "leaves another token, and the owner, out of what one token spent" do
    spend @token, Paced::CALLS
    strangers_calls Paced::STRANGERS
    assert_equal 429, ping

    assert_equal 200, ping(mcp_token(:read))
    get dev_session_path
    get command_probes_path(format: :json)
    assert_response :success
    get root_path
    assert_response :success
  end

  test "counts whoever has no token Brain knows as one, whatever they make up, and lets who has one in all the same" do
    revoked = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]).tap(&:revoke) }.token
    made_up = [ nil, revoked, "inventado", "inventado-dois" ]

    assert_equal [ 401 ], Paced::STRANGERS.times.map { ping(made_up[it % 4]) }.uniq
    made_up.each { assert_equal 429, ping(it), it.inspect }
    with_forgery_protection do
      post command_probes_path(format: :json), params: { title: "Assar a broa" }.to_json, headers: json("inventado-tres")
      assert_response :too_many_requests
    end
    assert_equal 200, ping
  end

  # A body that breaks fails as Rails parses it, before any controller asks who calls.
  test "counts a stranger on the commands' JSON face, with a token, with none, or with a body that breaks, and never the owner" do
    broken = { params: "{", headers: { "Content-Type" => "application/json" } }
    calls = [ -> { get command_probes_path(format: :json) }, -> { get command_probes_path, headers: { "Accept" => "application/json" } }, -> { post command_probes_path, **broken },
      -> { post command_probes_path(format: :json), **broken.deep_merge(headers: json("inventado")) }, -> { get command_probes_path, params: { format: "json" }, headers: { "Authorization" => "Bearer inventado" } } ]

    Paced::STRANGERS.times.each { calls[it % calls.size].().then { |status| assert_includes [ 400, 401 ], status } }
    calls.each_with_index do |call, position|
      assert_equal 429, call.(), position
      assert_equal "60", response.headers["Retry-After"]
      assert_equal({ "ok" => false, "error" => { "code" => "too_many_requests", "message" => I18n.t("brain.errors.too_many_requests"), "retry_after" => 60 } }, response.parsed_body)
    end
    assert_equal 429, ping("inventado"), "the same count"

    get root_path
    assert_response :unauthorized, "a page is no program's door"
    get "/up"
    assert_response :success
    get dev_session_path
    get command_probes_path(format: :json)
    assert_response :success
  end

  # A browser asks for it at each page it loads, with no cookie.
  test "never counts the app's manifest as a stranger's call, nor refuses it" do
    manifest = -> { get pwa_manifest_path(format: :json), headers: { "Accept" => "*/*" } }
    Paced::STRANGERS.succ.times { assert_equal 200, manifest.() }
    assert_equal 401, get(command_probes_path(format: :json))

    strangers_calls Paced::STRANGERS
    assert_equal 429, ping(nil)
    assert_equal 200, manifest.()
  end

  test "looks a token up once for the whole call, and writes nothing for a stranger's" do
    ping
    looked = []
    seen = ->(event) { looked << event.payload[:sql] if event.payload[:sql].match?(/access_tokens|INSERT|UPDATE/) }
    ActiveSupport::Notifications.subscribed(seen, "sql.active_record") { list }
    assert_response :success
    assert_equal 1, looked.size, looked.inspect

    looked.clear
    ActiveSupport::Notifications.subscribed(seen, "sql.active_record") { get command_probes_path(format: :json), headers: json("inventado") }
    assert_response :unauthorized
    assert_equal 1, looked.size, looked.inspect
  end

  test "lets through no more than the limit of those that come at once" do
    env = -> { Rack::MockRequest.env_for("/mcp", method: "POST", input: "{}", "HTTP_HOST" => "127.0.0.1", "CONTENT_TYPE" => "application/json") }
    ready = Queue.new
    threads = 8.times.map { Thread.new { ready.pop; 10.times.map { Rails.application.call(env.()).then { |status, _, body| body.close if body.respond_to?(:close); status } } } }
    8.times { ready << :go }

    assert_equal({ 401 => Paced::STRANGERS, 429 => 80 - Paced::STRANGERS }, threads.flat_map(&:value).tally)
  end

  test "gives the recall hook a count of its own, refused with nothing of the prompt read" do
    recall = -> { post recall_hook_path, params: { prompt: "qual a cor do gato do vizinho?" }.to_json, headers: json(@token); response.status }

    assert_equal({ 204 => Paced::PROMPTS }, Paced::PROMPTS.times.map { recall.() }.tally)
    recalled = false
    just_before(Memory::Hook, :recall) { |*| recalled = true }
    assert_equal 429, recall.()
    assert_not recalled
    assert_equal "60", response.headers["Retry-After"]
    assert_equal 200, ping, "the agent's reads go on"
  end

  test "keeps no token in the store nor in the log" do
    log = StringIO.new
    Rails.logger.broadcast_to(sink = ActiveSupport::Logger.new(log, level: :debug))
    spend @token, Paced::CALLS
    ping
    list
    keys = Paced::STORE.instance_variable_get(:@data).keys.join(" ")

    assert_includes keys, AccessToken.digest(@token)
    assert_not_includes keys, @token
    assert_includes log.string, "/mcp"
    assert_not_includes log.string, @token
  ensure
    Rails.logger.stop_broadcasting_to(sink)
  end

  private
    def ping(token = @token)
      mcp_rpc "ping", {}, token: token
      response.status
    end

    def list
      get command_probes_path(format: :json), headers: json(@token)
      response.status
    end

    def json(token) = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json", "Accept" => "application/json" }

    # So many calls of the token's, all at once: what Rails' own count would hold after them. The tests fail if Rails names it another way.
    def spend(token, calls)
      Paced::STORE.increment("rate-limit:token:#{AccessToken.digest(token)}", calls, expires_in: Paced::WINDOW)
    end

    def strangers_calls(calls) = calls.times { ping(nil) }

    def with_forgery_protection
      was, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = was
    end
end
