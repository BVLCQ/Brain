require "test_helper"
require "fugit"

# Saúde's daily drift check (P4-08d, spec/07 §6): what Conectar installed for each agent, read back from a fake home of
# its own (FakeHarnessMachine), never the machine's, with nothing written. Each part that is no longer as Conectar left
# it answers the reason Saúde words.
class Harness::DriftingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  URL = "http://127.0.0.1:3000".freeze
  OTHER_URL = "http://127.0.0.1:4000".freeze

  setup do
    @machine = @harness_machine.install_cli
    @home = @machine.root
  end

  test "reads each agent back as Conectar left it, then its server edited or gone, writing nothing" do
    %w[ claude-code codex cursor hermes ].each do |kind|
      harness = connect(kind)
      registration = harness.agent.registration(home: @machine.home)

      assert_equal [], read(harness), kind

      File.write(registration.path, File.read(registration.path).sub(URL, OTHER_URL))
      assert_equal [ :server_changed ], read(harness), "#{kind}: the address edited"

      File.write(registration.path, File.read(registration.path).sub(OTHER_URL, URL))
      registration.unregister(server(harness))
      assert_equal [ :server_missing ], read(harness), "#{kind}: the entry gone"

      registration.register(server(harness))
      assert_equal [], read(harness), kind
    end
  end

  test "reads the recall hook back: the entry edited or gone, the script changed by hand, the settings unreadable" do
    harness = connect("claude-code")
    hook = harness.hook(url: URL)
    settings = hook.settings.path
    script = hook.script.path
    assert_equal [], read(harness)

    File.write(settings, File.read(settings).sub(URL, OTHER_URL))
    assert_equal [ :hook_changed ], read(harness), "the address edited"
    File.write(settings, File.read(settings).sub(OTHER_URL, URL))

    File.write(script, "#!/bin/bash\nexit 0\n")
    assert_equal [ :hook_script_changed ], read(harness), "the script changed by hand"
    File.delete(script)
    assert_equal [ :hook_script_missing ], read(harness)

    hook.script.install
    File.write(settings, "{ esquecido,")
    assert_equal [ :hook_unreadable ], read(harness)
    File.delete(settings)
    assert_equal [ :hook_missing ], read(harness)
  end

  # A Claude Code connected before Conectar installed hooks (before P5-06) has the flag clear with the rest in place:
  # nothing of the hook is read, the drift is `hook_missing` until Conectar runs again, and a kind with no hook never reads one.
  test "reads an agent connected before the hook as missing it, and a Conectar again as clearing the drift" do
    harness = connect("claude-code")
    acting_as(:owner) { harness.update!(hook_installed: false) }
    assert_equal [ :hook_missing ], read(harness), "the entry is on disk, as Conectar left it: the flag decides"

    File.delete(harness.hook(url: URL).settings.path)
    assert_equal [ :hook_missing ], read(harness), "nothing of the hook is read while the flag is clear"

    connect(harness)
    assert harness.hook_installed?, "Conectar again installs the hook and records it"
    assert_equal [], read(harness)
  end

  test "reads the agent of a config folder there, and never the default account's files" do
    FileUtils.mkdir_p(File.join(@home, "codex-trabalho"))
    @machine.install_program("codex")
    harness = Harness.of("codex")
    acting_as(:owner) { harness.change_config_folder("~/codex-trabalho", url: URL) }
    connect(harness)

    assert_equal [], read(harness)
    assert_not File.exist?(File.join(@home, ".codex"))

    FileUtils.rm_rf(File.join(@home, "codex-trabalho/skills/brain3"))
    File.write(File.join(@home, "codex-trabalho/config.toml"), "")
    assert_equal %i[ server_missing skill_missing ], read(harness)
  end

  test "reads the address of the newest Conectar that wrote Brain's server" do
    harness = connect("hermes")
    acting_as(:owner) { harness.update!(mcp_registered: false, cli_installed: false, skill_installed: false) }
    perform_enqueued_jobs { acting_as(:owner) { harness.connect(scopes: %w[ read ], url: OTHER_URL) } }

    assert_equal [], read(harness.reload)
    assert_includes File.read(harness.agent.registration(home: @machine.home).path), OTHER_URL
  end

  test "reads a server that is not this agent's, or a config that does not read, in words with no path" do
    harness = connect("claude-code")
    config = File.join(@home, ".claude.json")

    File.write(config, JSON.generate("mcpServers" => { "brain3" => { "command" => "/usr/local/bin/forno-demo" } }))
    assert_equal [ :server_foreign ], read(harness)

    File.write(config, "{ \"mcpServers\": ")
    assert_equal [ :server_unreadable ], read(harness)

    File.delete(config)
    File.write(File.join(@home, ".claude/outro.json"), "{}")
    File.symlink(File.join(@home, ".claude/outro.json"), config)
    assert_equal [ :server_unreadable ], read(harness), "a link in the way is never followed"
  end

  test "reads the token revoked, its file gone or open to others" do
    harness = connect("codex")
    token = File.join(@home, ".config/brain/agents/codex.token")

    File.chmod(0o644, token)
    assert_equal [ :token_file_open ], read(harness)

    File.delete(token)
    assert_equal [ :token_file_missing ], read(harness)

    acting_as(:owner) { harness.access_tokens.active.each(&:revoke) }
    assert_equal [ :token_revoked ], read(harness), "a revoked token is what the owner sees first"
  end

  test "reads the skill changed by hand, left incomplete, or gone, and the CLI the registration calls gone" do
    harness = connect("cursor")
    skill = File.join(@home, ".cursor/skills/brain3")

    File.chmod(0o000, File.join(skill, "SKILL.md"))
    expected = File.readable?(File.join(skill, "SKILL.md")) ? [] : [ :skill_unreadable ] # root reads it anyway
    assert_equal expected, harness.reload.drift, "a file of the skill that does not read"
    File.chmod(0o644, File.join(skill, "SKILL.md"))

    File.write(File.join(skill, "prompts/dump.md"), "o dono mexeu")
    assert_equal [ :skill_changed ], read(harness)

    File.delete(File.join(skill, "prompts/dump.md"))
    assert_equal [ :skill_stale ], read(harness)

    FileUtils.rm_rf(skill)
    File.delete(@machine.command)
    assert_equal %i[ cli_missing skill_missing ], read(harness)
  end

  test "says a config that does not read as that, in an agent connected before marks, whose file is what tells whose it is" do
    harness = connect("cursor")
    File.delete(File.join(@home, ".config/brain/agents/cursor.brain"))
    assert_equal [], read(harness), "it knows the token, and the entry names its port"

    File.write(File.join(@home, ".cursor/mcp.json"), "{ esquecido")
    assert_raises(Harness::Refused) { harness.taken_by_another? }
    assert_equal [ :server_unreadable ], read(harness)
  end

  test "reads a skill folder that leads out of the home as unreadable, never following it" do
    harness = connect("hermes")
    outside = File.realpath(Dir.mktmpdir("brain-drift-outside"))
    FileUtils.rm_rf(File.join(@home, ".hermes/skills/brain3"))
    File.symlink(outside, File.join(@home, ".hermes/skills/brain3"))

    assert_equal [ :skill_unreadable ], read(harness)
    assert_empty Dir.children(outside)
  ensure
    FileUtils.rm_rf(outside) if outside
  end

  test "reads nothing of an agent not connected or of another kind, and a Desconectar that left Brain's files as such" do
    assert_equal [], Harness.of("codex").drift
    assert_equal [], Harness.new(slug: "forno-demo", name: "Outro", agent_kind: "outro", mcp_registered: true, cli_installed: true).drift

    harness = connect("cursor")
    config = File.join(@home, ".cursor/mcp.json")
    File.write(config, File.read(config).sub("{", "{ esquecido,"))
    acting_as(:owner) { harness.disconnect }

    assert harness.reload.leftover?
    assert_equal [ :leftover ], read(harness)
  end

  test "reads under a read command's guard, as brain_health does for a token" do
    harness = connect("codex")
    File.chmod(0o644, File.join(@home, ".config/brain/agents/codex.token"))

    assert_equal [ :token_file_open ], ActiveRecord::Base.while_preventing_writes { harness.drift }
  end

  test "runs Saúde's checks every day from the schedule, as the system, reading every agent's drift" do
    schedule = YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "agents_drift_check")
    assert_equal({ "class" => "Harness::DriftCheckJob", "schedule" => "every day at 8am" }, schedule)
    assert Fugit.parse(schedule["schedule"]).is_a?(Fugit::Cron)

    connect("codex")
    File.chmod(0o644, File.join(@home, ".config/brain/agents/codex.token"))
    presence = nil
    @machine.define_singleton_method(:executable?) { |path| (presence = Current.presence) && File.file?(path) && File.executable?(path) }

    report = Harness::DriftCheckJob.perform_now

    assert_equal "system", presence
    assert_equal [ "aviso", "drift" ], [ report["agents"].level, report["agents"].reason ]
    assert_match(/Codex: outras contas deste computador podem ler o arquivo do token/, report["agents"].cause)
  end

  private
    def connect(kind_or_harness)
      harness = kind_or_harness.is_a?(Harness) ? kind_or_harness : Harness.of(kind_or_harness)
      @machine.install(harness.agent_kind) if harness.config_dir.blank?
      acting_as(:owner) { harness.update!(mcp_registered: false, cli_installed: false) } if harness.persisted?
      run = acting_as(:owner) { harness.connect(scopes: %w[ read relay ], url: URL) }
      perform_enqueued_jobs
      assert run.reload.succeeded?, run.steps.map(&:message).compact.join
      harness.reload
    end

    # The drift, with the home the same after as before.
    def read(harness)
      before = @machine.tree
      harness.reload.drift.tap { assert_equal before, @machine.tree, "the drift check writes nothing" }
    end

    def server(harness)
      Harness::Registration::Server.new(command: @machine.command, url: URL, token_file: File.join(@home, ".config/brain/agents/#{harness.slug}.token"))
    end
end
