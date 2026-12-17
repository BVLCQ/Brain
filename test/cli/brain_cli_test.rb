require "test_helper"
require "open3"
require "socket"
require "puma"
require "puma/configuration"
require "puma/launcher"

class BrainCliTest < ActiveSupport::TestCase
  CLI_PATH = Rails.root.join("bin/brain").to_s
  TEST_TOKEN = "p0-cli-probe-token"

  setup do
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  test "prints version using Ruby stdlib without loading Rails" do
    out, err, status = Open3.capture3(
      { "RUBYOPT" => "" },
      RbConfig.ruby, "--disable-gems", CLI_PATH, "--version"
    )
    assert status.success?, "stderr: #{err}"
    assert_equal "brain #{Brain::Constants::VERSION}\n", out
  end

  test "calls the shared controller action and bridges stdio MCP over HTTP" do
    Brain::BearerAuth.with_tokens(TEST_TOKEN => { client_id: "cli-test", scopes: %w[read write] }) do
      with_local_server do |base_url|
        env = { "BRAIN_URL" => base_url, "BRAIN_TOKEN" => TEST_TOKEN, "RUBYOPT" => "" }

        out, err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "probe", "list")
        assert status.success?, "stderr: #{err}"
        listed = JSON.parse(out)
        assert listed["ok"]
        assert_equal 2, listed.dig("data", "count")

        out, err, status = Open3.capture3(
          env, RbConfig.ruby, "--disable-gems", CLI_PATH,
          "probe", "create", "Revisar estoque de sal", "--note", "Pedido semanal"
        )
        assert status.success?, "stderr: #{err}"
        created = JSON.parse(out)
        assert created["ok"]
        assert_equal "cli", created.dig("data", "via")
        assert_equal "PROBE-0003", created.dig("data", "code")

        # Exercise stdio MCP bridge (brain mcp)
        requests = [
          { jsonrpc: "2.0", id: 1, method: "initialize", params: { protocolVersion: "2025-03-26", capabilities: {}, clientInfo: { name: "cli-bridge-test", version: "1" } } },
          { jsonrpc: "2.0", method: "notifications/initialized" },
          { jsonrpc: "2.0", id: 2, method: "tools/list", params: {} },
          { jsonrpc: "2.0", id: 3, method: "tools/call", params: { name: "brain_probe_list", arguments: {} } }
        ].map { |r| JSON.generate(r) }.join("\n") + "\n"

        out, err, status = Open3.capture3(
          env, RbConfig.ruby, "--disable-gems", CLI_PATH, "mcp",
          stdin_data: requests
        )
        assert status.success?, "stderr: #{err}"
        lines = out.lines.map { |l| JSON.parse(l) }
        assert_equal 3, lines.size
        assert_equal Brain::Constants::MCP_SERVER_NAME, lines[0].dig("result", "serverInfo", "name")
        assert_equal %w[brain_probe_list brain_probe_create brain_health], lines[1].dig("result", "tools").map { |t| t["name"] }
        mcp_list = JSON.parse(lines[2].dig("result", "content", 0, "text"))
        assert_equal 3, mcp_list.dig("data", "count")

        # ANSI escape sequences are stripped in --md output
        CommandProbeStore.create(title: "\e[31mAlerta\e[0m de forno", via: "seed")
        out, err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "probe", "list", "--md")
        assert status.success?, "stderr: #{err}"
        refute_includes out, "\e"
        assert_includes out, "Alerta de forno"
      end
    end
  end

  # `brain health --json` (B-07, spec/03 §4): the checks Saúde shows, from its JSON face; `--md` one line per check.
  test "prints Saúde's checks as JSON and as one line per check" do
    Brain::BearerAuth.with_tokens(TEST_TOKEN => { client_id: "cli-test", scopes: %w[read] }) do
      with_local_server do |base_url|
        env = { "BRAIN_URL" => base_url, "BRAIN_TOKEN" => TEST_TOKEN, "RUBYOPT" => "" }

        out, err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "health", "--json")
        assert status.success?, "stderr: #{err}"
        assert_equal Health::Checks.all.map(&:check), JSON.parse(out).dig("data", "checks").map { it["check"] }

        out, err, status = Open3.capture3(env, RbConfig.ruby, "--disable-gems", CLI_PATH, "health", "--md")
        assert status.success?, "stderr: #{err}"
        assert_includes out, "- ok · **Originais** — Todos os originais estão na pasta."

        _out, _err, status = Open3.capture3(env.merge("BRAIN_TOKEN" => "sem-acesso"), RbConfig.ruby, "--disable-gems", CLI_PATH, "health")
        assert_not status.success?
      end
    end
  end

  private

  def with_local_server
    server = Puma::Server.new(Rails.application)
    server.add_tcp_listener("127.0.0.1", 0)
    port = server.connected_ports.first
    server.run
    yield "http://127.0.0.1:#{port}"
  ensure
    server&.stop(true)
  end
end
