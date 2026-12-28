require "test_helper"

# The restriction a run Brain starts puts a connected agent under (F-08, L-11; spec/07 §5; the P0-06 matrix): each agent's
# argv and environment, Brain's server alone in a config file of Brain's, the working folder of Brain's, the harness's
# allow rules in the allow-list, and never a bypass flag. An agent that cannot be restricted, one not connected or not on
# the machine, is refused with a reason. In a fake home (FakeHarnessMachine); the agent never runs.
class Harness::RestrictionTest < ActiveSupport::TestCase
  URL = FakeHarnessMachine::URL
  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"

  setup do
    @machine = @harness_machine
    @harness = harnesses(:claude_code)
    @work_dir = @machine.work_dir
  end

  test "starts Claude Code restricted: no built-in tool, Brain's tools allowed, dontAsk, Brain's server alone in a config of Brain's" do
    program = @machine.install_program("claude-code")
    restriction = Harness::Restriction.new(@harness, prompt: "Id desta rodada: run-9107.", url: URL, work_dir: @work_dir)

    argv = restriction.argv
    assert_equal program, argv.first
    assert_equal [ "-p", "Id desta rodada: run-9107.", "--output-format", "json", "--strict-mcp-config", "--mcp-config", restriction.config_path,
      "--tools", "", "--allowedTools" ], argv[1..10]
    allowed = argv[11...argv.index("--permission-mode")]
    assert_includes allowed, "mcp__brain3__brain_tasks"
    assert_includes allowed, "mcp__brain3__brain_review"
    assert_includes allowed, "mcp__brain3__brain_overview"
    assert_not_includes allowed, "mcp__brain3__brain_doors", "a door is never in a restricted run's allow-list"
    assert_equal [ "--permission-mode", "dontAsk" ], argv.last(2)
    assert_not_includes argv, "--resume"
    (Harness::Restriction::BYPASS_FLAGS + %w[ --dangerously-allow-all ]).each { |flag| assert_not_includes argv, flag, flag }
    assert argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass/i) }, "no bypass flag, in any spelling"

    restriction.write_config
    assert_equal @work_dir.to_s, File.dirname(restriction.config_path)
    config = JSON.parse(File.read(restriction.config_path))
    assert_equal [ "brain3" ], config["mcpServers"].keys
    assert_equal({ "type" => "stdio", "command" => @machine.command,
      "args" => [ "mcp", "--url", URL, "--token-file", Harness::TokenFile.new(slug: "claude-code", home: @machine.home).path ] }, config["mcpServers"]["brain3"])
    assert_equal 0o600, File.stat(restriction.config_path).mode & 0o777
    assert_equal @machine.environment, restriction.env
  end

  test "puts the harness's allow rules in the allow-list, and the config folder in the environment" do
    @machine.install_program("claude-code")
    @harness.rules_file.write(%w[ Read mcp__github__get_issue ])
    config_dir = File.join(@machine.root, "conta-demo")
    FileUtils.mkdir_p(config_dir)
    acting_as(:owner) { @harness.update!(config_dir:) }
    restriction = Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir)

    allowed = restriction.argv[11...restriction.argv.index("--permission-mode")]
    assert_equal %w[ Read mcp__github__get_issue ], allowed.last(2)
    assert_equal config_dir, restriction.env["CLAUDE_CONFIG_DIR"]
    assert_equal @machine.environment.merge("CLAUDE_CONFIG_DIR" => config_dir), restriction.env
  end

  test "hands a door run exactly the tools its declaration registered, and nothing of Brain's own list" do
    program = @machine.install_program("claude-code")
    @harness.rules_file.write(%w[ Read ])
    restriction = Harness::Restriction.new(@harness, prompt: "Cria a pasta da encomenda.", url: URL, work_dir: @work_dir,
      allowed: %w[ mcp__google__drive_folder_create ])

    allowed = restriction.argv[11...restriction.argv.index("--settings")]
    assert_equal %w[ mcp__google__drive_folder_create ], allowed, "the door's tools alone, named as the agent knows them"
    assert_not_includes allowed, "mcp__brain3__brain_tasks"
    assert_not_includes allowed, "Read", "no allow rule rides with a door's tools"
    assert_equal program, restriction.argv.first

    restriction.write_config
    assert_equal({ "mcpServers" => {} }, JSON.parse(File.read(restriction.config_path)), "no way into Brain beside the door's tools")
  end

  test "hands a run that reads by his connectors those tools beside Brain's, with no allow rule, and never one that writes, to another agent or beside a door's" do
    @machine.install_program("claude-code")
    @harness.rules_file.write(%w[ Read ])
    reads = %w[ mcp__claude_ai_Gmail__get_thread ]
    restriction = Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, connectors: reads, session: SESSION)

    assert_equal [ "mcp__brain3__brain_query", *reads ], restriction.allowed_tools.last(2)
    assert_not_includes restriction.argv, "Read"
    assert_not_includes restriction.argv, "--strict-mcp-config"
    assert_equal [ "--permission-mode", "dontAsk", "--resume", SESSION ], restriction.argv.last(4)
    restriction.write_config
    assert_equal [ "brain3" ], JSON.parse(File.read(restriction.config_path))["mcpServers"].keys

    hermes = Harness.of("hermes").tap { it.mcp_registered = true }
    [ [ @harness, %w[ mcp__claude_ai_Gmail__get_thread mcp__claude_ai_Gmail__send_message ], nil ], [ @harness, %w[ mcp__web__fetch ], nil ], [ @harness, %w[ Bash ], nil ], [ @harness, %w[ mcp__claude_ai_Gmail ], nil ],
      [ @harness, %w[ mcp__brain3__brain_read ], nil ], [ hermes, reads, nil ], [ @harness, reads, reads ], [ @harness, reads, Harness::Restriction::NO_TOOLS ] ].each do |harness, connectors, allowed|
      refused = assert_raises(Harness::Refused, [ harness.slug, connectors, allowed ].inspect) do
        Harness::Restriction.new(harness, prompt: "x", url: URL, work_dir: @work_dir, connectors:, allowed:)
      end
      assert_equal [ :connector_tools, I18n.t("harnesses.refusals.connector_tools") ], [ refused.reason, Harness::Kinds.message_for(refused) ]
    end
  end

  test "refuses a door run on an agent whose toolset would be Brain's whole" do
    @machine.install_program("hermes")
    harness = Harness.of("hermes").tap { it.mcp_registered = true }

    refused = assert_raises(Harness::Refused) do
      Harness::Restriction.new(harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: %w[ mcp__google__create_file ])
    end
    assert_equal :door_unsupported, refused.reason
    assert_equal I18n.t("harnesses.refusals.door_unsupported"), Harness::Kinds.message_for(refused)
  end

  test "refuses a door run with no tool to hand" do
    @machine.install_program("claude-code")

    error = assert_raises(Harness::Refused) do
      Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: [])
    end
    assert_equal :door_tools, error.reason
  end

  test "runs with no tool at all when the run asks for none (P6-01a): no --allowedTools, dontAsk stays" do
    @machine.install_program("claude-code")
    restriction = Harness::Restriction.new(@harness, prompt: "Liste as ferramentas.", url: URL, work_dir: @work_dir, allowed: Harness::Restriction::NO_TOOLS)

    argv = restriction.argv
    assert_not_includes argv, "--allowedTools"
    assert_equal [ "--permission-mode", "dontAsk" ], argv.last(2)
    (Harness::Restriction::BYPASS_FLAGS).each { |flag| assert_not_includes argv, flag }

    restriction.write_config
    assert_equal({ "mcpServers" => {} }, JSON.parse(File.read(restriction.config_path)), "nothing to call, whatever his own settings allow")
    assert_includes argv.each_cons(2).to_a, [ "--settings", '{"disableAllHooks":true,"enableArtifact":false}' ]
    assert_not_includes Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir).argv, "--settings"
  end

  test "loads his connectors for a run apart from Brain alone, and refuses by name what writes but what that run was handed" do
    @machine.install_program("claude-code")
    build = ->(allowed) { Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, allowed:, with_connectors: true) }
    writers = Source::Kind.write_tools.map { "mcp__*__#{it}" }
    assert_raises(ArgumentError) { build.(nil) }

    door = build.(%w[ mcp__outro_nome__trash_file mcp__outro_nome__get_file_metadata ])
    assert_equal writers - %w[ mcp__*__trash_file ] + Harness::Restriction::PUBLISHERS, door.refused_tools
    assert_includes door.argv, "--setting-sources="
    assert_not_includes door.argv, "--strict-mcp-config"
    assert_not_includes build.(%w[ mcp__claude_ai_Claude_Docs__create ]).refused_tools, "mcp__claude_ai_Claude_Docs__*"

    assert_equal Harness::Restriction::PUBLISHERS, build.(Harness::Restriction::NO_TOOLS).refused_tools, "any other refusal would hide a tool the check has to list"
    assert_empty Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: %w[ mcp__a__b ]).refused_tools, "the strict flag needs none"
  end

  test "refuses a door run handed one of Brain's own tools, by this Brain's name or Brain 2's read-tool shape" do
    @machine.install_program("claude-code")
    [ %w[ mcp__brain3__brain_tasks mcp__brain3__brain_settings ], %w[ mcp__google__create_event mcp__brain2__brain_query ],
      %w[ mcp__other__brain_read ], %w[ MCP__brain3__brain_tasks ], %w[ mcp__Brain3__brain_read ], %w[ mcp__X__brain_tasks ] ].each do |tools|
      restriction = Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: tools)

      error = assert_raises(Harness::Refused, tools.inspect) { restriction.argv }
      assert_equal :door_tools_brain, error.reason
    end
    assert I18n.exists?(:door_tools_brain, scope: "harnesses.refusals")
  end

  test "runs the tool-less probe on claude-code, and refuses it on a harness that cannot run one yet (P6-01a)" do
    @machine.install_program("claude-code")
    restriction = Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: Harness::Restriction::NO_TOOLS)
    assert_not_includes restriction.argv, "--allowedTools", "claude-code runs it: the flag omitted whole, dontAsk denies the rest"

    program = @machine.install_program("hermes")
    harness = Harness.of("hermes").tap { it.mcp_registered = true }
    refused = assert_raises(Harness::Refused) do
      Harness::Restriction.new(harness, prompt: "x", url: URL, work_dir: @work_dir, allowed: Harness::Restriction::NO_TOOLS)
    end
    assert_equal :no_tools_unsupported, refused.reason
    assert_equal I18n.t("harnesses.refusals.no_tools_unsupported"), Harness::Kinds.message_for(refused), "the owner reads Brain's words"
    assert_empty @machine.calls.select { it.argv.first == program }, "nothing started"
  end

  test "resumes a session by its id, and refuses one that does not read as a session" do
    @machine.install_program("claude-code")
    argv = Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, session: SESSION).argv
    assert_equal [ "--resume", SESSION ], argv.last(2)
    assert_equal [ "--resume", "a2345678" ], Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir,
      session: "a2345678").argv.last(2), "a session of the minimum length, led by a letter or a digit, is taken"

    # The bypass flag is 30 characters of the allowed charset but leads with the dash a session never does.
    [ "x" * 65, "abc; rm -rf", "--yolo", "--dangerously-skip-permissions", "-2345678", "a\u2028b", "s x" ].each do |session|
      refused = assert_raises(Harness::Refused, session) { Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, session:) }
      assert_equal :session_invalid, refused.reason, session
    end
    assert_not_includes Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir, session: " \u2028").argv, "--resume",
      "a blank session is none"
  end

  test "starts Hermes with the toolset of Brain's server alone, and resumes too" do
    program = @machine.install_program("hermes")
    harness = Harness.of("hermes").tap { it.mcp_registered = true }
    restriction = Harness::Restriction.new(harness, prompt: "x", url: URL, work_dir: @work_dir, session: SESSION)

    assert_equal [ program, "chat", "-Q", "--oneshot", "--ignore-rules", "-t", "mcp-brain3", "--resume", SESSION, "-q", "x" ], restriction.argv
    assert restriction.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_equal @machine.environment, restriction.env
    assert_not_includes Harness::Restriction.new(harness, prompt: "x", url: URL, work_dir: @work_dir).argv, "--resume"
  end

  test "refuses an agent that cannot be restricted, one not connected, and one not on this machine, each with its reason" do
    %w[ codex cursor ].each do |kind|
      refused = assert_raises(Harness::Refused, kind) { Harness::Restriction.new(Harness.of(kind).tap { it.mcp_registered = true }, prompt: "x", url: URL, work_dir: @work_dir) }
      assert_equal :cannot_restrict, refused.reason, kind
    end
    refused = assert_raises(Harness::Refused) { Harness::Restriction.new(Harness.of("hermes"), prompt: "x", url: URL, work_dir: @work_dir) }
    assert_equal :not_connected, refused.reason
    refused = assert_raises(Harness::Refused) { Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @work_dir).argv }
    assert_equal :program_missing, refused.reason, "no program on the (empty) PATH"
    %w[ cannot_restrict not_connected program_missing prompt_invalid session_invalid ].each { |reason| assert I18n.exists?(reason, scope: "harnesses.refusals"), reason }
  end

  test "refuses a prompt that is empty or too long" do
    [ "", " ", "x" * 10_001 ].each do |prompt|
      refused = assert_raises(Harness::Refused) { Harness::Restriction.new(@harness, prompt:, url: URL, work_dir: @work_dir) }
      assert_equal :prompt_invalid, refused.reason
    end
  end

  test "a door's run takes a longer one, which still fits in a command line of Windows" do
    door = ->(size) { Harness::Restriction.new(@harness, prompt: "x" * size, url: URL, work_dir: @work_dir, allowed: %w[ mcp__claude_ai_Google_Docs__update_doc ]) }
    assert door.(24_000)
    assert_equal :prompt_invalid, assert_raises(Harness::Refused) { door.(24_001) }.reason
    assert_operator Harness::Restriction::DOOR_PROMPT_MAX, :<, 32_767 - 4_000
    { "x" * 25_000 => true, "x" * 25_001 => false, '"' * 12_500 => true, '"' * 12_501 => false, '\"' * 6_250 => true, '\"' * 6_251 => false, "\\" * 25_000 => true }.each do |prompt, taken|
      assert_equal taken, Harness::Restriction.line_takes?(prompt), prompt.first(4)
    end
  end
end
