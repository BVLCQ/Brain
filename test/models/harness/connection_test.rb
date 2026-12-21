require "test_helper"

# What Conectar and Desconectar write in each agent's home (F-09, spec/07 §6, P4-08's Done when): the MCP server in the
# agent's own config, the token file it reads, and the agent skill. One test per agent, each in a fake home that already
# holds the agent's other servers and Brain 2's `brain` entry, so connecting keeps them, and disconnecting leaves the
# home byte for byte as it was. Never the machine's home.
class Harness::ConnectionTest < ActiveSupport::TestCase
  TOKEN = "tok-#{"f" * 40}".freeze
  DATA_DIR = "/nao-existe/brain-dados".freeze

  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-harness-home"))
    File.chmod(0o755, @dir)
    @home = Harness::Home.new(@dir)
  end

  teardown { FileUtils.rm_rf(@dir) }

  test "connects and disconnects Claude Code in .claude.json, keeping its state and Brain 2's server" do
    FileUtils.mkdir_p(File.join(@dir, ".claude"), mode: 0o755)
    seed ".claude.json", JSON.pretty_generate(
      "numStartups" => 12,
      "mcpServers" => { "brain" => { "type" => "stdio", "command" => "/opt/brain2/brain", "args" => [ "mcp" ], "env" => { "BRAIN_HOME" => "/opt/vault-demo" } } },
      "projects" => { "/forno-e-farinha" => { "allowedTools" => [] } }
    ) + "\n", mode: 0o600

    round_trip "claude-code" do |agent, path|
      data = JSON.parse(File.read(path))
      assert_equal %w[ numStartups mcpServers projects ], data.keys, "the rest of the document, in its order"
      assert_equal [ "brain", "brain3" ], data["mcpServers"].keys
      assert_equal({ "type" => "stdio", "command" => command, "args" => [ "mcp", "--url", url, "--token-file", token_path(agent) ] }, data["mcpServers"]["brain3"])
      assert_equal 0o600, File.stat(path).mode & 0o777, "the file keeps the mode it had"
      assert File.file?(File.join(@dir, ".claude/skills/brain3/SKILL.md"))
    end
  end

  test "connects and disconnects Codex in a marked block of config.toml, after Brain 2's own block" do
    seed ".codex/config.toml", <<~TOML
      model = "o4-mini"

      # >>> brain: servidor MCP somente-leitura (gerenciado por `brain harness`) >>>
      [mcp_servers.brain]
      command = "/opt/brain2/brain"
      args = ["mcp"]
      # <<< brain <<<

      [mcp_servers.forno]
      command = "forno-mcp"
    TOML

    round_trip "codex" do |agent, path|
      text = File.read(path)
      assert text.start_with?(File.read(File.join(@dir, ".codex/config.toml.seed"))), "everything outside the block is kept"
      assert_includes text, "[mcp_servers.brain3]\ncommand = #{command.to_json}\nargs = [\"mcp\", \"--url\", \"#{url}\", \"--token-file\", #{token_path(agent).to_json}]\n"
      assert_equal 1, text.scan(Harness::Registration::Block::OPEN).size
      assert File.file?(File.join(@dir, ".codex/skills/brain3/SKILL.md"))
    end
  end

  test "connects and disconnects Cursor in mcp.json, keeping its other servers" do
    seed ".cursor/mcp.json", JSON.pretty_generate("mcpServers" => { "forno" => { "url" => "http://127.0.0.1:4000/mcp" } }) + "\n"

    round_trip "cursor" do |agent, path|
      servers = JSON.parse(File.read(path))["mcpServers"]
      assert_equal [ "forno", "brain3" ], servers.keys
      assert_equal 0o644, File.stat(path).mode & 0o777
      assert File.file?(File.join(@dir, ".cursor/skills/brain3/SKILL.md"))
    end
  end

  test "connects and disconnects Hermes under its own mcp_servers, keeping comments and Brain 2's server" do
    seed ".hermes/config.yaml", <<~YAML
      # Hermes da padaria
      model: qwen3-8b
      mcp_servers:
          # o Brain 2
          brain:
              command: /opt/brain2/brain
              args: [mcp]
          forno:
              url: http://127.0.0.1:4000/mcp
      toolsets: [web]
    YAML

    round_trip "hermes" do |agent, path|
      text = File.read(path)
      data = Psych.safe_load(text)
      assert_equal %w[ brain brain3 forno ], data["mcp_servers"].keys.sort
      assert_equal({ "command" => command, "args" => [ "mcp", "--url", url, "--token-file", token_path(agent) ] }, data["mcp_servers"]["brain3"])
      assert_equal [ "web" ], data["toolsets"]
      assert_includes text, "# Hermes da padaria\n"
      assert_includes text, "    # >>> Brain 3", "the block sits at the indent of the servers"
      assert File.file?(File.join(@dir, ".hermes/skills/brain3/SKILL.md"))
    end
  end

  test "connects and disconnects Claude Code's recall hook in settings.json, keeping the owner's own hooks" do
    seed ".claude/settings.json", JSON.pretty_generate(
      "model" => "opus", "hooks" => { "PreToolUse" => [ { "matcher" => "Bash", "hooks" => [ { "type" => "command", "command" => "echo oi" } ] } ] }
    ) + "\n", mode: 0o600
    FileUtils.mkdir_p(File.join(@dir, ".config/brain"), mode: 0o700)
    harness = harnesses(:claude_code)
    before = tree
    hook = Harness::Hook.new(harness, home: @home, url:)
    assert_equal :missing, hook.settings.state(hook)

    assert_equal [ :written, :written ], hook.install

    assert File.file?(hook.script.path)
    assert_equal :present, hook.settings.state(hook)
    data = JSON.parse(File.read(hook.settings.path))
    assert_equal [ { "matcher" => "Bash", "hooks" => [ { "type" => "command", "command" => "echo oi" } ] } ], data["hooks"]["PreToolUse"]
    assert_equal hook.entry, data.dig("hooks", "UserPromptSubmit", 0, "hooks", 0)
    assert_no_match TOKEN, File.read(hook.settings.path), "the token never goes into the agent's config"

    assert_equal [ :removed, :removed ], hook.uninstall
    assert_equal before, tree, "the home is as it was"
    assert_equal [ :missing, :missing ], hook.uninstall, "a second Desconectar finds nothing to remove"
  end

  test "connects each agent with a config folder of its own, and leaves the default account's files alone" do
    {
      "claude-code" => [ "claude-trabalho", ".claude.json" ], "codex" => [ "codex-trabalho", "config.toml" ],
      "hermes" => [ "hermes-trabalho", "config.yaml" ]
    }.each do |kind, (folder, file)|
      FileUtils.mkdir_p(File.join(@dir, folder))
      agent = Harness::Agent.fetch(kind)
      config_dir = Harness::ConfigFolder.judge("~/#{folder}", home: @home, data_dir: DATA_DIR)

      assert_equal :written, agent.registration(home: @home, config_dir:).register(server(agent))
      install_skill(agent, config_dir)

      assert File.file?(File.join(@dir, folder, file)), kind
      assert File.file?(File.join(@dir, folder, "skills/brain3/SKILL.md")), kind
      assert_equal({ agent.variable => File.join(@dir, folder) }, agent.environment(config_dir:))
    end

    assert_not File.exist?(File.join(@dir, ".claude.json"))
    assert_not File.exist?(File.join(@dir, ".codex"))
    assert_not File.exist?(File.join(@dir, ".hermes"))
  end

  test "refuses a config folder for Cursor, which reads the home's servers whatever it is given" do
    FileUtils.mkdir_p(File.join(@dir, "cursor-trabalho"))
    config_dir = Harness::ConfigFolder.judge("~/cursor-trabalho", home: @home, data_dir: DATA_DIR)

    refused = assert_raises(Harness::Refused) { Harness::Agent.fetch("cursor").registration(home: @home, config_dir:) }
    assert_equal :config_folder_unsupported, refused.reason
    assert_empty Dir.children(File.join(@dir, "cursor-trabalho"))
  end

  private
    def round_trip(kind)
      agent = Harness::Agent.fetch(kind)
      registration = agent.registration(home: @home)
      # The folders the owner already has: the CLI's config folder, and the agent's skills folder with a skill of his.
      FileUtils.mkdir_p(File.join(@dir, ".config/brain"), mode: 0o700)
      FileUtils.mkdir_p(File.join(agent.skills_root(home: @home), "padaria"), mode: 0o755)
      before = tree

      assert_equal :missing, registration.state(server(agent))
      assert_equal :written, registration.register(server(agent))
      Harness::TokenFile.new(slug: kind, home: @home).write(TOKEN)
      install_skill(agent, "")

      assert_equal :present, registration.state(server(agent))
      assert_equal :unchanged, registration.register(server(agent)), "a second Conectar writes nothing"
      assert_equal "#{TOKEN}\n", File.read(token_path(agent))
      assert_equal 0o600, File.stat(token_path(agent)).mode & 0o777
      assert_no_match TOKEN, File.read(registration.path), "the token never goes into the agent's config"
      yield agent, registration.path

      assert_equal :removed, registration.unregister(server(agent))
      Harness::TokenFile.new(slug: kind, home: @home).remove
      Brain::Cli::SkillInstall.new(agent: agent.skill_agent, home: @dir, root: agent.skills_root(home: @home)).uninstall

      assert_equal :missing, registration.state(server(agent))
      assert_equal before, tree, "the home is as it was"
      assert_equal :missing, registration.unregister(server(agent)), "a second Desconectar finds nothing to remove"
    end

    def server(agent)
      Harness::Registration::Server.new(command:, url:, token_file: token_path(agent))
    end

    def install_skill(agent, config_dir)
      Brain::Cli::SkillInstall.new(agent: agent.skill_agent, home: @dir, root: agent.skills_root(home: @home, config_dir:)).call
    end

    def command = File.join(@dir, ".local/bin/brain3")
    def url = "http://127.0.0.1:3000"

    def token_path(agent)
      Harness::TokenFile.new(slug: agent.kind, home: @home).path
    end

    # A file the agent already had, and a copy of it to compare against.
    def seed(relative, content, mode: 0o644)
      path = File.join(@dir, relative)
      FileUtils.mkdir_p(File.dirname(path), mode: 0o755)
      File.write(path, content)
      File.chmod(mode, path)
      File.write("#{path}.seed", content)
    end

    # Every file and folder under the home, with its bytes and mode.
    def tree
      Dir.glob("**/*", File::FNM_DOTMATCH, base: @dir).reject { File.basename(it) == "." }.sort.to_h do |relative|
        path = File.join(@dir, relative)
        [ relative, File.directory?(path) ? :folder : [ File.binread(path), File.stat(path).mode & 0o777 ] ]
      end
    end
end
