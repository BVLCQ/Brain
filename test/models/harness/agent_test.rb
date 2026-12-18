require "test_helper"

# How Brain finds each agent on this machine and where it keeps its files (spec/07 §6). Detection reads the PATH and the
# home it is given, never the process's own, and only highlights (U4).
class Harness::AgentTest < ActiveSupport::TestCase
  setup do
    @dir = File.realpath(Dir.mktmpdir("brain-agent-home"))
    @bin = File.realpath(Dir.mktmpdir("brain-agent-bin"))
    @home = Harness::Home.new(@dir)
  end

  teardown { FileUtils.rm_rf([ @dir, @bin ]) }

  test "knows the four agents Agentes connects, by the kinds a harness records" do
    assert_equal Harness::AGENT_KINDS - [ "outro" ], Harness::Agent.all.map(&:kind)
    assert_equal %w[ claude codex cursor hermes ], Harness::Agent.all.map(&:skill_agent)
    assert_equal Brain::Cli::SkillInstall::AGENTS.keys, Harness::Agent.all.map(&:skill_agent)

    assert_raises(Harness::Refused) { Harness::Agent.fetch("outro") }
    assert_raises(Harness::Refused) { Harness::Agent.fetch("../claude") }
  end

  test "detects an agent by its program on the PATH, executable, in an absolute folder" do
    claude = File.join(@bin, "claude")
    File.write(claude, "#!/bin/sh\n")
    File.chmod(0o644, claude)
    agent = Harness::Agent.fetch("claude-code")

    assert_not agent.detected?(home: @home, path: @bin), "a file that does not run is not the agent"

    File.chmod(0o755, claude)
    assert agent.detected?(home: @home, path: "/nao/existe:#{@bin}")
    assert_equal claude, agent.executable(path: "/nao/existe:#{@bin}")
    assert_not agent.detected?(home: @home, path: "#{File.basename(@bin)}:"), "a relative folder depends on where Brain runs"
    assert_not agent.detected?(home: @home, path: ""), "an empty PATH holds nothing"
    assert_not Harness::Agent.fetch("codex").detected?(home: @home, path: @bin)
  end

  test "detects an agent by its folder in the home when its program is not on the PATH" do
    FileUtils.mkdir_p(File.join(@dir, ".hermes"))

    assert Harness::Agent.fetch("hermes").detected?(home: @home, path: "")
    assert_not Harness::Agent.fetch("cursor").detected?(home: @home, path: "")
  end

  test "keeps each agent's registration and skills in its default folder, or in the config folder it is given" do
    {
      "claude-code" => [ ".claude.json", ".claude/skills" ], "codex" => [ ".codex/config.toml", ".codex/skills" ],
      "cursor" => [ ".cursor/mcp.json", ".cursor/skills" ], "hermes" => [ ".hermes/config.yaml", ".hermes/skills" ]
    }.each do |kind, (file, skills)|
      agent = Harness::Agent.fetch(kind)

      assert_equal File.join(@dir, file), agent.registration_path(home: @home)
      assert_equal File.join(@dir, skills), agent.skills_root(home: @home)
      assert_equal({}, agent.environment)
    end

    claude = Harness::Agent.fetch("claude-code")
    assert_equal "/x/conta/.claude.json", claude.registration_path(home: @home, config_dir: "/x/conta")
    assert_equal "/x/conta/skills", claude.skills_root(home: @home, config_dir: "/x/conta")
    assert_equal({ "CLAUDE_CONFIG_DIR" => "/x/conta" }, claude.environment(config_dir: "/x/conta"))
    assert_equal({ "CODEX_HOME" => "/x/conta" }, Harness::Agent.fetch("codex").environment(config_dir: "/x/conta"))
    assert_equal({ "HERMES_HOME" => "/x/conta" }, Harness::Agent.fetch("hermes").environment(config_dir: "/x/conta"))

    cursor = Harness::Agent.fetch("cursor")
    %i[ registration_path skills_root ].each do |name|
      assert_equal :config_folder_unsupported, assert_raises(Harness::Refused) { cursor.public_send(name, home: @home, config_dir: "/x/conta") }.reason
    end
    assert_raises(Harness::Refused) { cursor.environment(config_dir: "/x/conta") }
  end
end
