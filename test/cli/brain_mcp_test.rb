require "test_helper"
require "open3"
require "puma"

# `brain mcp` end to end (spec/03 §4 and §5, P4-02 + P4-03): the real CLI, as an agent spawns it (Ruby without gems, a
# home of its own, no locale, none of the machine's Brain settings), resolving its token from its own 0600 config and
# handing it to Brain::McpBridge, which speaks JSON-RPC on stdio to /mcp on the app booted on a random port.
class BrainMcpTest < ActiveSupport::TestCase
  CLI = Rails.root.join("bin/brain").to_s
  INITIALIZE = { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "codex", version: "1" } } }
  INITIALIZED = { jsonrpc: "2.0", method: "notifications/initialized" }
  LIST = { jsonrpc: "2.0", id: 2, method: "tools/list", params: {} }

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
    @home = Dir.mktmpdir("brain-mcp-home")
  end

  teardown do
    FileUtils.rm_rf(@home)
  end

  test "runs initialize, tools/list and a call through the CLI's own token, with no locale" do
    token = issue(%w[ read write ])
    title = "Separar o fermento às 5h ☕"

    with_server do |url|
      save_config(url:, token:)
      out, err, status = brain_mcp(INITIALIZE, INITIALIZED, LIST, call(3, "brain_probes", action: "create", params: { title: }))

      assert status.success?, err
      lines = out.lines.map { JSON.parse(it) }
      assert_equal [ 1, 2, 3 ], lines.pluck("id")
      assert_equal Brain::Constants::MCP_SERVER_NAME, lines[0].dig("result", "serverInfo", "name")
      assert_includes lines[0].dig("result", "instructions"), "Não consta"
      assert_includes lines[1].dig("result", "tools").pluck("name"), "brain_tasks"
      created = JSON.parse(lines[2].dig("result", "content", 0, "text"))
      assert_equal [ true, title, "mcp" ], [ created["ok"], created.dig("data", "title"), created.dig("data", "via") ]
      assert_not_includes out + err, token
    end
  end

  test "shows a read token its reads only, and the command layer refuses the write it cannot see" do
    token = issue(%w[ read ])

    with_server do |url|
      save_config(url:, token:)
      out, err, status = brain_mcp(INITIALIZE, LIST, call(3, "brain_people", action: "add", params: { name: "Fulana", source: "conversa" }))

      assert status.success?, err
      lines = out.lines.map { JSON.parse(it) }
      assert lines[1].dig("result", "tools").all? { it.dig("annotations", "readOnlyHint") }
      refused = lines[2].fetch("result")
      assert refused["isError"]
      assert_equal "forbidden_presence", JSON.parse(refused.dig("content", 0, "text")).dig("error", "code")
    end
  end

  test "answers every request with an error of its own id once the token is revoked, and never prints it" do
    access_token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
    acting_as(:owner) { access_token.revoke }

    with_server do |url|
      save_config(url:, token: access_token.token)
      out, err, status = brain_mcp(INITIALIZE, INITIALIZED, LIST)

      assert status.success?, err
      lines = out.lines.map { JSON.parse(it) }
      assert_equal [ 1, 2 ], lines.pluck("id")
      assert lines.all? { it.dig("error", "data", "status") == 401 }
      assert_not_includes out + err, access_token.token
    end
  end

  test "refuses a config others can read before anything is sent" do
    token = issue(%w[ read ])

    with_server do |url|
      save_config(url:, token:, mode: 0o644)
      out, err, status = brain_mcp(INITIALIZE)

      assert_not status.success?
      assert_empty out
      assert_includes err, "0644"
      assert_not_includes err, token
      assert_empty @requests
    end
  end

  test "runs the server Conectar registers in an agent's config: the address and the token file, with no CLI config" do
    token = issue(%w[ read relay ])
    home = Harness::Home.new(@home)
    token_file = Harness::TokenFile.new(slug: "codex", home:)
    token_file.write(token)

    with_server do |url|
      server = Harness::Registration::Server.new(command: CLI, url:, token_file: token_file.path)
      out, err, status = brain_mcp(INITIALIZE, INITIALIZED, LIST, args: server.args)

      assert status.success?, err
      lines = out.lines.map { JSON.parse(it) }
      assert_equal Brain::Constants::MCP_SERVER_NAME, lines[0].dig("result", "serverInfo", "name")
      assert_includes lines[1].dig("result", "tools").pluck("name"), "brain_health"
      assert_not_includes out + err, token

      File.chmod(0o644, token_file.path)
      @requests.clear
      out, err, status = brain_mcp(INITIALIZE, args: server.args)
      assert_not status.success?
      assert_empty out
      assert_includes err, "0644"
      assert_empty @requests, "a token file others may read is never used"
    end
  end

  private
    def issue(scopes)
      acting_as(:owner) { AccessToken.issue(name: "Codex", scopes:) }.token
    end

    def call(id, tool, **arguments)
      { jsonrpc: "2.0", id:, method: "tools/call", params: { name: tool, arguments: } }
    end

    # The CLI as an agent spawns it: a home of its own, no locale, none of the machine's Brain settings.
    def brain_mcp(*messages, args: [ "mcp" ])
      env = { "HOME" => @home, "RUBYOPT" => "", "LANG" => nil, "LC_ALL" => nil, "LC_CTYPE" => nil, "BRAIN_URL" => nil, "BRAIN_TOKEN" => nil,
        "BRAIN_DATA_DIR" => nil, "BRAIN_APP_DIR" => nil, "XDG_CONFIG_HOME" => nil, "XDG_DATA_HOME" => nil }
      Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI, *args, stdin_data: messages.map { "#{JSON.generate(it)}\n" }.join)
    end

    def save_config(url:, token:, mode: 0o600)
      path = File.join(@home, ".config/brain/cli.json")
      FileUtils.mkdir_p(File.dirname(path), mode: 0o700)
      File.write(path, JSON.generate({ "url" => url, "token" => token }))
      File.chmod(mode, path)
    end

    def with_server
      @requests = []
      app = Rails.application
      recorder = ->(env) { @requests << env["PATH_INFO"]; app.call(env) }
      server = Puma::Server.new(recorder)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      yield "http://127.0.0.1:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end
end
