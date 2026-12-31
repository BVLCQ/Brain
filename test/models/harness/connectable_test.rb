require "test_helper"

# Conectar, Testar agora and Desconectar (F-09, spec/07 §6, P4-08c), each in a fake home of its own (FakeHarnessMachine),
# never the machine's: the live job's steps write the token file, Brain's server in the agent's config and the skill, and
# test the connection through the registration; Desconectar leaves the home as it was. Only the owner, in person, does
# any of it: an agent alone, an agent relaying him and an unattended run are refused before anything is written.
class Harness::ConnectableTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, DiskFixtures

  URL = "http://127.0.0.1:3000".freeze

  setup do
    @machine = @harness_machine.install_cli
    @home = @machine.root
  end

  test "connects each agent, testing it through its registration, and disconnects it back to the home as it was" do
    %w[ codex cursor hermes ].each do |kind|
      seed_agent(kind)
      before = @machine.tree
      harness = Harness.of(kind)

      run = connect(harness)

      assert run.succeeded?, "#{kind}: #{run.steps.map(&:message).compact.join}"
      assert_equal %w[ token mcp cli skill hook test ], run.steps.map(&:key)
      harness.reload
      assert [ harness.mcp_registered, harness.cli_installed, harness.skill_installed ].all?, kind
      assert_not harness.hook_installed, "Codex, Cursor and Hermes have no hook yet: each declares its own when verified live (ADR-0023 item 5)"

      token = File.read(token_path(kind)).chomp
      issued = AccessToken.authenticate(token)
      assert_equal [ harness, %w[ read relay ] ], [ issued.harness, issued.scopes ]
      assert_equal 0o600, File.stat(token_path(kind)).mode & 0o777
      registration = harness.agent.registration(home: @machine.home)
      assert_equal :present, registration.state(server(kind))
      assert_no_match token, File.read(registration.path), "the token never goes into the agent's config"
      assert File.file?(File.join(@home, harness.agent.folder, "skills/brain3/SKILL.md"))

      probe = @machine.calls.last
      assert_equal [ @machine.command, "mcp", "--url", URL, "--token-file", token_path(kind) ], probe.argv
      assert_equal Harness::Probe::INPUT, probe.stdin
      assert_equal [ @home, "C.UTF-8" ], probe.env.values_at("HOME", "LANG")

      connected = harness.events.find_by!(action: "harness_connected")
      assert_equal({ "agent" => harness.name, "scopes" => %w[ read relay ], "folder" => false }, connected.particulars)
      assert_equal [ "owner", "owner" ], [ connected.presence, connected.actor_kind ]

      acting_as(:owner) { harness.disconnect }

      assert_equal before, @machine.tree, "#{kind}: the home is as it was"
      assert issued.reload.revoked?
      assert_not harness.reload.connected?
      assert_equal :irreversible, harness.events.find_by!(action: "harness_disconnected").undo_state
    end
  end

  test "connects Claude Code in the home's .claude.json, writing relaying off and writing on when the owner ticks them" do
    harness = harnesses(:claude_code)
    @machine.install("claude-code")
    acting_as(:owner) { harness.update!(mcp_registered: false, cli_installed: false) }

    run = connect(harness, scopes: %w[ read write ])

    assert run.succeeded?
    assert File.file?(File.join(@home, ".claude.json"))
    assert_equal %w[ read write ], AccessToken.authenticate(File.read(token_path("claude-code")).chomp).scopes
  end

  test "installs the recall hook for Claude Code with the rest, and Desconectar takes it away with the home as it was" do
    seed_agent("claude-code")
    settings = File.join(@home, ".claude/settings.json")
    File.write(settings, JSON.pretty_generate("model" => "opus") + "\n")
    before = @machine.tree
    harness = Harness.of("claude-code")

    run = connect(harness)

    assert run.succeeded?, run.steps.map(&:message).compact.join
    assert_equal [ "feito", "feito", "feito", "feito", "feito", "feito" ], run.steps.map(&:state)
    assert harness.reload.hook_installed?, "the one agent whose hook Conectar installs (ADR-0023 item 5)"
    script = File.join(@home, ".config/brain/hooks/recall.sh")
    assert_equal Harness::Hook::SCRIPT.binread, File.binread(script)
    entry = JSON.parse(File.read(settings)).dig("hooks", "UserPromptSubmit", 0, "hooks", 0)
    assert_includes entry.fetch("command"), "BRAIN_HOOK_URL=#{URL} BRAIN_HOOK_TOKEN_FILE=#{token_path("claude-code")} #{script}"
    assert_no_match File.read(token_path("claude-code")), File.read(settings), "the token never goes into the agent's config"
    assert_equal [], harness.drift, "Saúde reads the hook back as Conectar left it"

    acting_as(:owner) { harness.disconnect }

    assert_equal before, @machine.tree, "the home is as it was"
    assert_not harness.reload.connected?
  end

  test "says the hook stayed when Claude Code's settings will not give Brain's entry up, the token revoked all the same" do
    harness = Harness.of("claude-code")
    connect(harness)
    settings = File.join(@home, ".claude/settings.json")
    File.write(settings, "{ esquecido,")
    broken = File.binread(settings)

    kept = acting_as(:owner) { harness.disconnect }.refusals

    assert_equal [ :unparseable ], kept.values.map(&:reason)
    assert harness.access_tokens.all?(&:revoked?)
    assert_equal broken, File.binread(settings), "the owner's file is left as he left it"
    assert harness.reload.hook_installed, "the entry stayed, so Desconectar is offered again"
    assert_not File.exist?(File.join(@home, ".config/brain/hooks/recall.sh")), "the script Brain owns went"
    assert harness.reload.leftover?
    assert_equal "hook", harness.events.find_by!(action: "harness_disconnected").particulars["kept"]
    assert_equal :leftover, Harness::Roster.new["claude-code"].state

    File.write(settings, JSON.generate("model" => "opus"))
    assert_empty acting_as(:owner) { harness.disconnect }.refusals
    assert_not harness.reload.connected?
    assert_equal [], JSON.parse(File.read(settings)).keys - [ "model" ], "the keys Brain's entry was alone in went with it"
  end

  test "takes Desconectar back as the undo of Conectar, for the owner alone" do
    harness = Harness.of("codex")
    connect(harness)
    event = harness.events.find_by!(action: "harness_connected")

    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { event.undo } }
    assert harness.reload.connected?

    acting_as(:owner) { event.undo }
    assert_not harness.reload.connected?
    assert_not File.exist?(token_path("codex"))
    assert_equal event, harness.events.find_by!(action: "harness_disconnected").undoes_event
  end

  test "issues a new token on each Conectar and revokes the old one only once the new one is in its file" do
    harness = Harness.of("hermes")
    connect(harness)
    first = harness.access_tokens.sole
    acting_as(:owner) { harness.update!(mcp_registered: false, cli_installed: false, skill_installed: false) }

    connect(harness)

    assert first.reload.revoked?
    live = harness.access_tokens.active.sole
    assert_equal live, AccessToken.authenticate(File.read(token_path("hermes")).chomp)
  end

  test "keeps Conectar, Testar agora, Desconectar and the config folder the owner's in person" do
    harness = Harness.of("codex")
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { harness.connect(scopes: %w[ read ], url: URL) } }
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { harness.change_config_folder("", url: URL) } }
    end
    assert_equal 0, harness_runs
    assert_not harness.persisted?

    connect(harness)
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { harness.start_test(url: URL) } }
      assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { acting_as(who) { harness.disconnect } }
    end
    assert harness.reload.connected?
    assert File.exist?(token_path("codex"))
  end

  test "refuses an agent relaying the owner a retry of a Conectar that stopped, which would issue a token in his name" do
    @machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    run = connect(Harness.of("codex"))
    assert run.failed?
    tokens = AccessToken.count

    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { run.retry } }
    assert_raises(Brain::Error) { acting_as(:agent) { run.retry } }
    assert_raises(Brain::Error) { acting_as(:unattended) { run.retry } }
    assert run.reload.failed?
    assert_equal tokens, AccessToken.count
    assert acting_as(:owner) { run.retry }
  end

  test "stops at the CLI when the wrapper is not there, in plain words, and Tentar de novo goes on once it is" do
    FileUtils.rm_f(@machine.command)
    harness = Harness.of("codex")

    run = connect(harness)

    assert run.failed?
    assert_equal %w[ feito feito falhou a-fazer a-fazer a-fazer ], run.steps.map(&:state)
    assert_equal I18n.t("harnesses.refusals.cli_missing"), run.steps.third.message
    assert_not harness.reload.connected?

    @machine.install_cli
    acting_as(:owner) { run.retry }
    perform_enqueued_jobs
    assert run.reload.succeeded?
    assert harness.reload.connected?
    assert_equal 1, harness.access_tokens.active.count, "the token step did not run again"
  end

  test "writes nothing over a brain3 server that is not this Brain's, and says so without the file's path" do
    config = File.join(@home, ".cursor/mcp.json")
    FileUtils.mkdir_p(File.dirname(config))
    File.write(config, JSON.pretty_generate("mcpServers" => { "brain3" => { "command" => "/opt/outro/brain3" } }) + "\n")
    before = File.binread(config)

    run = connect(Harness.of("cursor"))

    assert run.failed?
    step = run.steps.find { it.key == "mcp" }
    assert_equal I18n.t("harnesses.refusals.foreign"), step.message
    assert_not_includes step.message, @home
    assert_equal before, File.binread(config)
  end

  test "says the test failed when Brain refuses the token through the registration, and passes once it answers" do
    @machine.answer = ->(_call) { FakeHarnessMachine::UNAUTHORIZED }
    harness = Harness.of("hermes")

    run = connect(harness)

    assert run.failed?
    assert_equal [ "test", I18n.t("harnesses.refusals.probe_unauthorized") ], run.steps.find(&:failed?).then { [ it.key, it.message ] }
    assert harness.reload.connected?, "what Conectar installed stays; only the test failed"

    @machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    test = start_test(harness)
    assert_equal I18n.t("harnesses.refusals.probe_silent"), test.steps.sole.message

    @machine.answer = ->(_call) { FakeHarnessMachine::ANSWERED }
    assert start_test(harness).succeeded?
  end

  test "fails Testar agora when the registration changed or the token file is open, without calling anything" do
    harness = Harness.of("codex")
    connect(harness)
    calls = @machine.calls.size

    File.chmod(0o644, token_path("codex"))
    assert_equal I18n.t("harnesses.refusals.probe_token"), start_test(harness).steps.sole.message

    File.chmod(0o600, token_path("codex"))
    config = harness.agent.registration(home: @machine.home).path
    File.write(config, File.read(config).sub(URL, "http://127.0.0.1:4000"))
    assert_equal I18n.t("harnesses.refusals.probe_changed"), start_test(harness).steps.sole.message
    assert_equal calls, @machine.calls.size
  end

  test "refuses Testar agora on an agent that is not connected, and a second job while one runs" do
    harness = Harness.of("codex")
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { harness.start_test(url: URL) } }

    @machine.install("codex")
    acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) } }
    assert_equal I18n.t("harnesses.refusals.running", agent: "Codex"), error.message
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { harness.disconnect } }
    assert_equal 1, harness_runs
  end

  test "refuses an address off loopback before it starts anything" do
    refused = assert_raises(Harness::Refused) { acting_as(:owner) { Harness.of("codex").connect(scopes: %w[ read ], url: "http://forno-demo.example:3000") } }

    assert_equal :server, refused.reason
    assert_equal 0, harness_runs
  end

  test "cleans up a Conectar that stopped halfway, and stops its job" do
    harness = Harness.of("hermes")
    seed_agent("hermes")
    skill = File.join(@home, ".hermes/skills/brain3/SKILL.md")
    FileUtils.mkdir_p(File.dirname(skill))
    File.write(skill, "a skill do dono\n")
    before = @machine.tree

    run = connect(harness)
    assert_equal [ "skill", I18n.t("harnesses.refusals.skill") ], run.steps.find(&:failed?).then { [ it.key, it.message ] }
    assert File.exist?(token_path("hermes"))
    assert_includes File.read(File.join(@home, ".hermes/config.yaml")), "brain3"

    acting_as(:owner) { harness.disconnect }

    assert run.reload.canceled?
    assert_equal before, @machine.tree, "Brain's server and token file went; the owner's own skill file stayed"
    assert harness.access_tokens.all?(&:revoked?)
  end

  test "revokes the token and takes its file away even when the agent's config will not give Brain's server up" do
    harness = Harness.of("cursor")
    seed_agent("cursor")
    connect(harness)
    token = harness.access_tokens.sole
    config = File.join(@home, ".cursor/mcp.json")
    File.write(config, File.read(config).sub("{", "{ esquecido,"))
    broken = File.binread(config)

    kept = acting_as(:owner) { harness.disconnect }.refusals

    assert_equal [ :unparseable ], kept.values.map(&:reason)
    assert token.reload.revoked?, "Desconectar's promise: the token is revoked"
    assert_not File.exist?(token_path("cursor"))
    assert_not File.exist?(File.join(@home, ".cursor/skills/brain3"))
    assert_equal broken, File.binread(config), "the owner's file is left as he left it"
    assert harness.reload.mcp_registered, "the server stayed, so Desconectar is offered again"
    assert_not harness.skill_installed
    event = harness.events.find_by!(action: "harness_disconnected")
    assert_equal "server", event.particulars["kept"]

    entry = Harness::Roster.new[:cursor]
    assert_equal :leftover, entry.state
    assert_not entry.connected?, "the token is revoked, so the agent is not shown as connected"
    assert_not entry.testable?
    assert entry.disconnectable?

    File.write(config, File.read(config).sub("{ esquecido,", "{"))
    assert_empty acting_as(:owner) { harness.disconnect }.refusals
    assert_not harness.reload.connected?
    assert_not_includes File.read(config), "brain3"
  end

  test "says the token file stayed when it alone would not go, the token revoked all the same" do
    harness = Harness.of("codex")
    connect(harness)
    just_before(File, :delete) { raise Errno::EACCES }

    kept = acting_as(:owner) { harness.disconnect }.refusals

    assert_equal({ token_file: :unwritable }, kept.transform_values(&:reason))
    assert harness.access_tokens.all?(&:revoked?)
    assert_not harness.reload.connected?, "the token file has no flag of its own"
    assert_equal "token_file", harness.events.find_by!(action: "harness_disconnected").particulars["kept"]
    assert File.exist?(token_path("codex"))
  end

  # -- Whose the files are --------------------------------------------------------------------------------------------

  test "touches nothing of the agent's when nobody can read whose token is there, and goes on once he puts it right" do
    harness = Harness.of("claude-code")
    connect(harness)
    acting_as(:owner) { harness.rules_file.write([ "Read" ]) }
    File.rename(token_path("claude-code"), elsewhere = File.join(@home, "token-guardado"))
    File.symlink(elsewhere, token_path("claude-code"))
    before = @machine.tree

    kept = acting_as(:owner) { harness.disconnect }.refusals

    assert_equal({ server: :token_unread, hook: :token_unread, token_file: :token_unread, skill: :token_unread }, kept.transform_values(&:reason))
    assert_equal before.except(".config/brain/agents/claude-code.rules"), @machine.tree, "only what he allowed went, the safe side"
    assert harness.access_tokens.all?(&:revoked?)
    assert harness.reload.leftover?, "Desconectar is there to press again"

    File.rename(elsewhere, token_path("claude-code"))
    assert_empty acting_as(:owner) { harness.disconnect }.refusals
    assert_not harness.reload.connected?
    assert_empty @machine.tree.keys.grep(/recall|\.token|skills\/brain3/)
  end

  test "takes its own files away by a token it revoked before, and by none at all" do
    harness = Harness.of("codex")
    [ -> { harness.access_tokens.each { |token| acting_as(:owner) { token.revoke } } }, -> { File.delete(token_path("codex")) } ].each do |change|
      connect(harness)
      change.call

      assert_not acting_as(:owner) { harness.disconnect }.another
      assert_empty @machine.tree.keys.grep(/\.token|skills\/brain3/)
      assert_not_includes File.read(File.join(@home, ".codex/config.toml")), "brain3"
      harness.reload
    end
  end

  test "changes nothing of an agent another Brain connected since: its scopes, its config folder and its test are refused" do
    harness = Harness.of("codex")
    connect(harness)
    FileUtils.mkdir_p(File.join(@home, "codex-trabalho"))
    another_brain_takes("codex")
    before, calls = @machine.tree, @machine.calls.size

    acting_as(:owner) do
      [ -> { harness.change_scopes(%w[ read write ]) }, -> { harness.change_config_folder("~/codex-trabalho", url: URL) } ].each do |act|
        assert_equal :of_another, assert_raises(Harness::Refused, &act).reason
      end
    end
    assert_equal I18n.t("harnesses.refusals.of_another"), start_test(harness).steps.sole.message

    assert_equal [ before, calls ], [ @machine.tree, @machine.calls.size ]
    assert_equal "", harness.reload.config_dir
    assert_equal 1, harness.access_tokens.active.count
  end

  test "stops a Conectar taken up again once another Brain connected the agent, and a new one takes it" do
    FileUtils.rm_f(@machine.command)
    harness = Harness.of("codex")
    run = connect(harness)
    assert_equal "cli", run.steps.find(&:failed?).key
    @machine.install_cli
    another_brain_takes("codex")
    before = @machine.tree

    acting_as(:owner) { run.retry }
    perform_enqueued_jobs

    assert_equal [ "skill", I18n.t("harnesses.refusals.of_another") ], run.reload.steps.find(&:failed?).then { [ it.key, it.message ] }
    assert_equal before, @machine.tree

    acting_as(:owner) { harness.reload.disconnect }
    assert_equal before, @machine.tree
    assert connect(harness).succeeded?
    assert_not harness.taken_by_another?
  end

  test "changes a connected agent's scopes by a new token in its file, and its undo gives the old ones back" do
    harness = Harness.of("codex")
    connect(harness)
    first = harness.access_tokens.sole

    assert acting_as(:owner) { harness.change_scopes(%w[ read relay write ]) }
    assert first.reload.revoked?
    second = AccessToken.authenticate(File.read(token_path("codex")).chomp)
    assert_equal %w[ read relay write ], second.scopes
    assert_not acting_as(:owner) { harness.change_scopes(%w[ read write relay ]) }, "the same scopes change nothing"

    event = harness.events.find_by!(action: "harness_scopes_changed")
    assert_equal [ %w[ read relay ], %w[ read relay write ] ], event.particulars.values_at("before", "after")
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { harness.change_scopes(%w[ read ]) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { event.undo } }

    acting_as(:owner) { event.undo }
    assert second.reload.revoked?
    assert_equal %w[ read relay ], AccessToken.authenticate(File.read(token_path("codex")).chomp).scopes
  end

  test "refuses to change the scopes of an agent that is not connected" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Harness.of("codex").change_scopes(%w[ read ]) } }
  end

  # -- The config folder ----------------------------------------------------------------------------------------------

  test "keeps a config folder for an agent not yet connected, and Conectar then writes there alone" do
    FileUtils.mkdir_p(File.join(@home, "codex-trabalho"))
    @machine.install_program("codex")
    harness = Harness.of("codex")

    assert acting_as(:owner) { harness.change_config_folder("~/codex-trabalho", url: URL) }
    assert_equal File.join(@home, "codex-trabalho"), harness.reload.config_dir
    event = harness.events.find_by!(action: "harness_config_folder_changed")
    assert_equal({ "agent" => "Codex", "folder" => true, "reconnect" => false }, event.particulars)
    assert_not_includes event.particulars.to_json, @home, "the event keeps no path"

    run = connect(harness)

    assert run.succeeded?
    assert File.file?(File.join(@home, "codex-trabalho/config.toml"))
    assert File.file?(File.join(@home, "codex-trabalho/skills/brain3/SKILL.md"))
    assert_not File.exist?(File.join(@home, ".codex"))
    assert_equal({ "CODEX_HOME" => File.join(@home, "codex-trabalho") }, @machine.calls.last.env.slice("CODEX_HOME"))
    assert_not acting_as(:owner) { harness.change_config_folder(" ~/codex-trabalho ", url: URL) }, "the same folder changes nothing"
  end

  test "moves a connected agent to its new config folder: Brain's files leave the old one, and Conectar runs there" do
    harness = Harness.of("hermes")
    seed_agent("hermes")
    before = @machine.tree
    connect(harness)
    FileUtils.mkdir_p(File.join(@home, "hermes-trabalho"))

    acting_as(:owner) { harness.change_config_folder("~/hermes-trabalho", url: URL) }
    perform_enqueued_jobs

    assert harness.reload.connected?
    assert_equal :present, harness.agent.registration(home: @machine.home, config_dir: harness.config_dir).state(server("hermes"))
    assert File.file?(File.join(@home, "hermes-trabalho/skills/brain3/SKILL.md"))
    assert_equal before.except(".config/brain/agents"), @machine.tree.reject { |path, _| path.start_with?("hermes-trabalho", ".config/brain/agents") },
      "the default account's files are as they were"
    assert_equal [ true ], harness.events.where(action: "harness_config_folder_changed").map { it.particulars["reconnect"] }
    assert_equal 1, harness.access_tokens.active.count
  end

  test "cleans the old config folder of a Conectar that stopped, revokes its token and stops its job, when the folder changes" do
    seed_agent("codex")
    FileUtils.rm_f(@machine.command)
    before = @machine.tree
    harness = Harness.of("codex")
    run = connect(harness)
    assert_equal "cli", run.steps.find(&:failed?).key
    assert_includes File.read(File.join(@home, ".codex/config.toml")), "brain3"
    FileUtils.mkdir_p(File.join(@home, "codex-trabalho"))

    assert acting_as(:owner) { harness.change_config_folder("~/codex-trabalho", url: URL) }

    assert_not_includes File.read(File.join(@home, ".codex/config.toml")), "brain3"
    assert_not File.exist?(token_path("codex"))
    assert_empty harness.access_tokens.active
    assert run.reload.canceled?, "Tentar de novo would carry on in the new folder with the old one's state"
    assert_equal before, @machine.tree.reject { |path, _| path.start_with?("codex-trabalho") }, "the default account is as it was"
    event = harness.events.find_by!(action: "harness_config_folder_changed")
    assert_equal({ "agent" => "Codex", "folder" => true, "reconnect" => false, "cleaned" => true }, event.particulars)
    assert_equal "detected", Harness::Roster.new.entries.find { it.kind == "codex" }.state.to_s
  end

  test "changes the folder again of an agent never connected whose config is a link, which Brain never wrote in" do
    @machine.install("codex")
    FileUtils.mkdir_p(File.join(@home, "dotfiles"))
    File.write(File.join(@home, "dotfiles/config.toml"), "model = \"o4-mini\"\n")
    FileUtils.mkdir_p(File.join(@home, ".codex"))
    File.symlink(File.join(@home, "dotfiles/config.toml"), File.join(@home, ".codex/config.toml"))
    %w[ codex-trabalho codex-casa ].each { FileUtils.mkdir_p(File.join(@home, it)) }
    harness = Harness.of("codex")

    assert acting_as(:owner) { harness.change_config_folder("~/codex-trabalho", url: URL) }
    assert acting_as(:owner) { harness.change_config_folder("~/codex-casa", url: URL) }
    assert acting_as(:owner) { harness.change_config_folder("", url: URL) }
    assert_equal [ nil ], harness.events.where(action: "harness_config_folder_changed").map { it.particulars["cleaned"] }.uniq
  end

  test "refuses a config folder that is not one, outside the home, Brain's own, or for Cursor, writing nothing" do
    FileUtils.mkdir_p(File.join(@home, "cursor-trabalho"))
    harness = Harness.of("codex")
    {
      "~/nao-existe" => :config_folder_missing, "/" => :config_folder_outside_home, "~" => :config_folder_outside_home,
      "relativa" => :config_folder_invalid, "~/pasta nova" => :config_folder_invalid, "~/pasta nova" => :config_folder_invalid,
      "~/pasta\u0085nova" => :config_folder_invalid, "~/#{"a" * 1100}" => :config_folder_invalid, "~/.config/brain/agents" => :config_folder_brain
    }.each do |text, reason|
      FileUtils.mkdir_p(File.join(@home, ".config/brain/agents")) if reason == :config_folder_brain
      refused = assert_raises(Harness::Refused, text) { acting_as(:owner) { harness.change_config_folder(text, url: URL) } }
      assert_equal reason, refused.reason, text
    end

    refused = assert_raises(Harness::Refused) { acting_as(:owner) { Harness.of("cursor").change_config_folder("~/cursor-trabalho", url: URL) } }
    assert_equal :config_folder_unsupported, refused.reason
    assert_equal 0, Harness.where(slug: %w[ codex cursor ]).count
  end

  # -- Words ----------------------------------------------------------------------------------------------------------

  test "words every refusal a harness can give, in pt-BR, with no path in it" do
    reasons = Dir[Rails.root.join("app/models/harness/**/*.rb")].flat_map { File.read(it).scan(/(?:(?<!Undoable::)Refused\.new\(|refuse ):(\w+)/).flatten }.uniq
    reasons += %w[ probe_missing probe_changed probe_foreign probe_silent probe_unauthorized probe_failed ]

    assert_operator reasons.size, :>=, 25
    reasons.each do |reason|
      assert I18n.exists?("harnesses.refusals.#{reason}", :"pt-BR"), reason
      assert_no_match %r{/}, I18n.t("harnesses.refusals.#{reason}"), reason
    end
  end

  private
    # The files have one path for every Brain of the computer: the last to connect the agent has them.
    def another_brain_takes(kind) = File.write(token_path(kind), "token-do-outro-brain-da-padaria-demo\n") # secret-scan: allow

    SEEDS = {
      "claude-code" => [ ".claude.json", JSON.pretty_generate("numStartups" => 12, "mcpServers" => {}) + "\n" ],
      "codex" => [ ".codex/config.toml", "model = \"o4-mini\"\n" ],
      "cursor" => [ ".cursor/mcp.json", JSON.pretty_generate("mcpServers" => { "forno" => { "url" => "http://127.0.0.1:4000/mcp" } }) + "\n" ],
      "hermes" => [ ".hermes/config.yaml", "# Hermes da padaria\nmodel: qwen3-8b\n" ]
    }.freeze

    # The agent as installed, with what the owner already had: its config file, its skills folder and the CLI's folder.
    def seed_agent(kind)
      file, content = SEEDS.fetch(kind)
      @machine.install(kind)
      File.write(File.join(@home, file), content)
      FileUtils.mkdir_p(File.join(@home, Harness::Agent.fetch(kind).folder, "skills"))
      FileUtils.mkdir_p(File.join(@home, ".config/brain"), mode: 0o700)
    end

    # The agent is on this computer, or Conectar refuses (#384). The job runs on its own copy of the harness, as it would in
    # another process; the test's copy is read again after.
    def connect(harness, scopes: %w[ read relay ])
      @machine.install(harness.agent_kind) if harness.config_dir.blank?
      run = acting_as(:owner) { harness.connect(scopes:, url: URL) }
      perform_enqueued_jobs
      harness.reload
      run.reload
    end

    def start_test(harness)
      run = acting_as(:owner) { harness.start_test(url: URL) }
      perform_enqueued_jobs
      harness.reload
      run.reload
    end

    def harness_runs
      Run.where(kind: Harness::Connectable::RUN_KINDS).count
    end

    def token_path(kind)
      File.join(@home, ".config/brain/agents/#{kind}.token")
    end

    def server(kind)
      Harness::Registration::Server.new(command: @machine.command, url: URL, token_file: token_path(kind))
    end
end
