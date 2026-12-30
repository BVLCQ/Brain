require "test_helper"
require "open3"
require "stringio"

# `brain mcp`, the stdio bridge (spec/03 §4 and §5, P4-03): one JSON-RPC message per line in, one per line out, every
# request answered (with Brain's result or an error with its own id), the token the CLI gives it sent only where the
# CLI's address rule lets it go, and nothing on stdout or stderr a terminal could take as a control sequence.
class Brain::McpBridgeTest < ActiveSupport::TestCase
  TOKEN = "tok-#{"x" * 40}"
  URL = "http://127.0.0.1:8790"
  INITIALIZE = { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "codex", version: "1" } } }.to_json
  LIST = { jsonrpc: "2.0", id: 2, method: "tools/list" }.to_json
  INITIALIZED = { jsonrpc: "2.0", method: "notifications/initialized" }.to_json

  setup do
    @posted = []
  end

  test "relays each line to /mcp with the token in the header, and writes each answer on one line" do
    answers = [
      [ 200, "application/json", { jsonrpc: "2.0", id: 1, result: { protocolVersion: "2025-03-26", serverInfo: { name: "brain3" } } }.to_json ],
      [ 202, "", "" ],
      [ 200, "text/event-stream", "event: message\ndata: {\"jsonrpc\":\"2.0\",\ndata: \"id\":2,\"result\":{\"tools\":[]}}\n\n" ]
    ]

    out, err, status = bridge([ INITIALIZE, INITIALIZED, "", LIST ], answers:)

    assert_equal 0, status
    assert_empty err
    lines = out.lines
    assert_equal 2, lines.size
    assert_equal [ 1, 2 ], lines.map { JSON.parse(it)["id"] }
    assert_equal [ INITIALIZE, INITIALIZED, LIST ], @posted.map(&:first)
    assert @posted.all? { |_, headers| headers["Authorization"] == "Bearer #{TOKEN}" }
    assert_nil @posted.first.last["MCP-Protocol-Version"]
    assert_equal "2025-03-26", @posted.last.last["MCP-Protocol-Version"]
  end

  test "answers every request Brain refuses or cannot answer with an error of its own id, and a notification with nothing" do
    answers = [
      [ 401, "application/json", { error: "invalid_token", error_description: "Token inválido" }.to_json ],
      [ 401, "application/json", { error: "invalid_token" }.to_json ],
      [ 403, "application/json", { jsonrpc: "2.0", id: nil, error: { code: -32_600, message: "Forbidden: Invalid Host header" } }.to_json ],
      Errno::ECONNREFUSED.new("connect(2) for 127.0.0.1:8790 with #{TOKEN}"),
      Brain::McpBridge::TooLarge.new,
      [ 500, "text/html", "<h1>erro</h1>" ],
      [ 200, "text/html", "<h1>não é JSON-RPC</h1>" ],
      [ 429, "application/json", { jsonrpc: "2.0", id: nil, error: { code: -32_000, message: I18n.t("brain.errors.too_many_requests"), data: { status: 429, retry_after: 60 } } }.to_json ]
    ]
    requests = [ LIST, INITIALIZED ] + (3..8).map { { jsonrpc: "2.0", id: it, method: "tools/list" }.to_json }

    out, err, status = bridge(requests, answers:)

    assert_equal 0, status
    errors = out.lines.map { JSON.parse(it) }
    assert_equal [ 2, 3, 4, 5, 6, 7, 8 ], errors.pluck("id")
    assert errors.all? { it.dig("error", "code") == Brain::McpBridge::BRAIN_ERROR }
    assert_includes errors[0].dig("error", "message"), "401"
    assert_includes errors[0].dig("error", "message"), "Token inválido"
    assert_includes errors[1].dig("error", "message"), "Invalid Host header"
    assert_includes errors[2].dig("error", "message"), "Não consegui falar com o Brain"
    assert_includes errors[3].dig("error", "message"), "limite"
    assert_equal 500, errors[4].dig("error", "data", "status")
    assert_includes errors[5].dig("error", "message"), "não respondeu"
    assert_includes errors[6].dig("error", "message"), I18n.t("brain.errors.too_many_requests")
    assert_not_includes out + err, TOKEN
  end

  test "refuses a line that is not JSON, or too long to read, and goes on to the next" do
    long = "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"x\",\"p\":\"#{"a" * Brain::McpBridge::LINE_LIMIT}\"}"
    answers = [ [ 200, "application/json", { jsonrpc: "2.0", id: 2, result: {} }.to_json ] ]

    out, _err, status = bridge([ "não é json", "42", long, LIST ], answers:)

    assert_equal 0, status
    lines = out.lines.map { JSON.parse(it) }
    assert_equal [ Brain::McpBridge::PARSE_ERROR ] * 3, lines.first(3).map { it.dig("error", "code") }
    assert_equal [ nil, nil, nil, 2 ], lines.pluck("id")
    assert_equal [ LIST ], @posted.map(&:first)
  end

  test "reads UTF-8 whatever the locale, and refuses a line that is not UTF-8" do
    answers = [ [ 200, "application/json", { jsonrpc: "2.0", id: 2, result: { title: "às 5h" } }.to_json ] ]
    call = { jsonrpc: "2.0", id: 2, method: "tools/call", params: { title: "às 5h" } }.to_json
    input = StringIO.new(("\xFF\xFE\n".b + "#{call}\n".b).force_encoding("US-ASCII"))

    out, _err, status = bridge([], answers:, input:)

    assert_equal 0, status
    lines = out.lines.map { JSON.parse(it) }
    assert_equal [ Brain::McpBridge::PARSE_ERROR, nil ], lines.map { it.dig("error", "code") }
    assert_equal "às 5h", lines.last.dig("result", "title")
    assert_equal "às 5h", JSON.parse(@posted.sole.first).dig("params", "title")
  end

  test "writes agent text so no control character reaches the terminal, and the agent reads it back whole" do
    text = "\e[31mvermelho\e[0m\u2028linha\u2029parágrafo\u0085nel\u009b2J\u007f"
    answers = [ [ 200, "application/json", JSON.generate({ jsonrpc: "2.0", id: 2, result: { content: [ { type: "text", text: } ] } }) ] ]

    out, _err, = bridge([ LIST ], answers:)

    assert_equal 1, out.lines.size
    [ "\e", "\u2028", "\u2029", "\u0085", "\u009b", "\u007f" ].each { assert_not_includes out, it }
    assert_equal text, JSON.parse(out).dig("result", "content", 0, "text")
  end

  test "refuses to start without a token it could send, and says so without the token" do
    [ "", "com espaço", "tok\u2028", "a" * 4097, "tok\e[31m" ].each do |token|
      out, err, status = bridge([ LIST ], answers: [], token:)

      assert_equal 1, status, token.inspect
      assert_includes err, "token do Brain válido"
      assert_empty out
      assert_not_includes err, token if token.present?
    end
    assert_empty @posted
  end

  test "never reads the CLI's config: the token is the one it is given" do
    source = Rails.root.join("lib/brain/mcp_bridge.rb").read

    assert_no_match(/\bFile\.|\bIO\.read|\bDir\.|cli\.json|ENV\[/, source)
  end

  test "sends the token by plain http only to this computer, and by https anywhere, as the CLI's address rule says" do
    [ "http://brain.example.test", "http://#{IPAddr.new(0xC0A8000A, Socket::AF_INET)}:8790", "http://127.0.0.1.example.test", "ftp://127.0.0.1",
      "http://voce:x@127.0.0.1:8790", "https://voce:x@brain.example.test", "não é endereço" ].each do |url|
      out, err, status = bridge([ LIST ], answers: [], url:)

      assert_equal 1, status, url
      assert_includes err, "o token só viaja", url
      assert_empty out
    end
    assert_empty @posted

    [ "http://localhost:8790", "http://[::1]:8790", "http://#{IPAddr.new(0x7F000002, Socket::AF_INET)}:8443", "https://brain.example.test" ].each do |url|
      _out, _err, status = bridge([], answers: [], url:)
      assert_equal 0, status, url
    end
  end

  test "names only the scheme, the host and the port of an address it refuses, never a password, a path or a query" do
    out, err, status = bridge([ LIST ], answers: [], url: "https://voce-demo:s3cret@brain.example.test:8443/caminho?token=abc#frag")

    assert_equal 1, status
    assert_includes err, "https://brain.example.test:8443"
    [ "s3cret", "voce-demo", "caminho", "token=abc", "frag" ].each { assert_not_includes err, it }
    assert_empty out

    _out, err, = bridge([ LIST ], answers: [], url: "http://voce-demo:s3cret@brain.example.test/p")
    assert_includes err, "http://brain.example.test:80"
    assert_not_includes err, "s3cret"

    _out, err, = bridge([ LIST ], answers: [], url: "http://voce-demo:se cret@brain.example.test/p q")
    assert_includes err, "o token só viaja"
    [ "se cret", "voce-demo", "brain.example.test" ].each { assert_not_includes err, it }
    assert_empty @posted
  end

  test "loads with the standard library alone, as bin/brain does" do
    out, err, status = Open3.capture3({ "RUBYOPT" => "" }, RbConfig.ruby, "--disable-gems", "-e",
      "require #{Rails.root.join("lib/brain/mcp_bridge.rb").to_s.dump}; print Brain::McpBridge::LINE_LIMIT, Brain::SafeJson.generate(\"\\u2028\")")

    assert status.success?, err
    assert_equal "#{Brain::McpBridge::LINE_LIMIT}\"\\u2028\"", out
  end

  test "starts no process and opens no connection of its own" do
    source = Rails.root.join("lib/brain/mcp_bridge.rb").read.lines.reject { it.lstrip.start_with?("#") }.join

    assert_no_match(/\b(?:spawn|system|exec|fork|popen|Open3|IO\.pipe|Process\.(?:spawn|fork|exec)|Kernel\.open|Net::|Socket)\b|`|%x/, source)
  end

  private
    def bridge(lines, answers:, url: URL, token: TOKEN, input: StringIO.new(lines.map { "#{it}\n" }.join))
      output, err = StringIO.new, StringIO.new
      queue = answers.dup
      post = lambda do |body, headers|
        @posted << [ body, headers ]
        answer = queue.shift or flunk "no answer left for #{body}"
        answer.is_a?(Exception) ? raise(answer) : answer
      end

      status = Brain::McpBridge.new(base_url: url, token:, post:, input:, output:, err:).run
      [ output.string, err.string, status ]
    end
end
