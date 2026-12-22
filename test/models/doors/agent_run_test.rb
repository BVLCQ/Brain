require "test_helper"

# The door run through the agent (P4-12, spec/06 §2, ADR-0007): the Core starts the restricted agent with exactly the
# tools the door declared — no Brain tool, no allow rule beside them — and refuses an unknown door, one without the
# owner's consent, one whose extension is off, a door that declares no tools for its agent, a run with no agent Brain
# can restrict, and a run without a token of its own. In a fake home (FakeHarnessMachine), whose answer stands in for
# the agent.
class Doors::AgentRunTest < ActiveSupport::TestCase
  include ConnectedAgent, TestExtension

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  TOOLS = %w[ balcao_list_orders balcao_mark_sent ].freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    connect_agent
    harnesses(:claude_code).rules_file.write(%w[ Read mcp__github__get_issue ])
    acting_as(:owner) { Extension.turn_on("encomendas", consent: %w[ encomendas ]) }
  end

  test "hands the agent exactly the tools the door declared, and nothing of Brain's own list" do
    result = Doors::AgentRun.call("encomendas", prompt: "Marca as encomendas que saíram: #{"ç" * 40}", token: issue_run_token)

    assert result.ok
    call = @machine.calls.last
    assert_allowed_only(call)
    assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_not_includes call.argv, "--resume"
    assert call.chdir.start_with?(@machine.root.to_s)
    assert_not(File.exist?(call.chdir), "the working folder goes with the run")
  end

  test "resumes the session the door run learned, under the same tools" do
    @machine.answer = ->(_call) { agent_result }
    result = Doors::AgentRun.call("encomendas", prompt: "segue", token: issue_run_token, session: SESSION)

    assert_equal SESSION, result.session
    call = @machine.calls.last
    assert_equal [ "--resume", SESSION ], call.argv[call.argv.index("--resume"), 2]
    assert_allowed_only(call)
  end

  test "refuses a door that is not declared, one without consent, and one whose extension is off" do
    error = assert_raises(Brain::Error::NotFound) { Doors::AgentRun.call("forno", prompt: "x", token: issue_run_token) }
    assert_equal "Não há porta declarada com este nome.", error.message

    acting_as(:owner) { @test_extension.reload.turn_off }
    door = DoorSetting.find_by!(door: "encomendas")
    error = assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("encomendas", prompt: "x", token: issue_run_token) }
    assert_equal "Tabela de encomendas está fechada: ligue-a em Portas, com a extensão dela ligada.", error.message
    assert door.enabled, "the consent is kept while the extension is off"
    assert_empty @machine.calls.select { it.argv.first.end_with?("/claude") }, "nothing started"
  end

  test "refuses a door that declares no tools for its agent, and a run with no agent Brain can restrict" do
    acting_as(:owner) { @test_extension.reload.turn_on }
    acting_as(:owner) { DoorSetting.create!(door: "batch_board", enabled: true) }
    error = assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("batch_board", prompt: "x", token: issue_run_token) }
    assert_equal "Quadro de fornadas não declarou as ferramentas do agente: nada foi iniciado.", error.message

    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    error = assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("encomendas", prompt: "x", token: issue_run_token) }
    assert_equal "Nenhum agente conectado em Agentes: a porta não corre.", error.message
    assert_empty @machine.calls.select { it.argv.first.end_with?("/claude") }
  end

  test "refuses a run without a token of its own, for the door's presence rules are the caller's to hold" do
    error = assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("encomendas", prompt: "x", token: nil) }
    assert_equal "A porta corre com um token da rodada dela, nunca com o seu.", error.message
  end

  test "refuses a run whose connection's last probe no longer lists a declared tool, and runs when it lists every one" do
    tools = DoorSetting.find_by!(door: "encomendas").tools
    Connections::Probe.create!(connection: "encomendas", status: "ok", tools: [ { "name" => tools.first, "inputs" => [] } ])

    error = assert_raises(Brain::Error::Validation) { Doors::AgentRun.call("encomendas", prompt: "x", token: issue_run_token) }
    assert_equal "Tabela de encomendas: o conector não tem mais #{tools.drop(1).join(", ")}. Sonde de novo em Conexões › Google: nada foi iniciado.", error.message
    assert_empty @machine.calls.select { it.argv.first.end_with?("/claude") }, "nothing started"

    Connections::Probe.create!(connection: "encomendas", status: "ok",
      tools: tools.map { |name| { "name" => name, "inputs" => [] } })
    result = Doors::AgentRun.call("encomendas", prompt: "Marca as que saíram", token: issue_run_token)

    assert result.ok
    assert_allowed_only(@machine.calls.last)
  end

  private
    def agent_result(denials: [], session: SESSION, ok: true, timed_out: false)
      document = { "type" => "result", "subtype" => "success", "session_id" => session, "is_error" => !ok, "permission_denials" => denials }
      FakeHarnessMachine::Result.new(ok:, out: JSON.pretty_generate(document), code: ok ? 0 : 1, timed_out:)
    end

    def issue_run_token
      acting_as(:system) { AccessToken.issue_run(name: "Porta encomendas", expires_at: 1.hour.from_now) }.token
    end

    # The allow-list, and what may never ride in it: a Brain tool, an allow rule of the harness's.
    def assert_allowed_only(call)
      allowed = call.argv[(call.argv.index("--allowedTools") + 1)...call.argv.index("--permission-mode")]
      assert_equal TOOLS, allowed
      assert_empty allowed.grep(/\A#{Regexp.escape("mcp__brain3__")}/), "no Brain tool rides with a door's tools"
      assert_empty allowed & harnesses(:claude_code).allow_rules, "no allow rule rides with a door's tools"
    end
end
