require "test_helper"

# The one restricted agent step of a live job (P8-04b): its token ends with it, however it ended, and its caller's words
# are the step's. What each job makes of it is in its own test (AutoSync::Agent, InboxDump, Setup::Draft).
class Harness::AgentStepTest < ActiveSupport::TestCase
  include ConnectedAgent

  setup do
    @run = runs(:resumed_agent)
    @step = Harness::AgentStep.new(@run, scope: "auto_sync.agent")
  end

  test "warns with the reason when no agent can run, and mints no token" do
    Harness.update_all(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)

    assert_no_difference -> { AccessToken.count } do
      assert_equal "agente indisponível: nenhum agente conectado em Agentes", assert_raises(Run::Warning) { @step.perform("Leia") { flunk } }.message
    end
  end

  test "revokes its token whether the agent answered, the caller refused its work or it never started" do
    @harness_machine.install_program("claude-code")
    connect_agent
    document = { "type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d", "is_error" => false, "permission_denials" => [] }
    @harness_machine.answer = ->(_call) { FakeHarnessMachine::Result.new(ok: true, out: JSON.generate(document), code: 0, timed_out: false) }

    acting_as(:system) do
      assert_equal "feito", @step.perform("Leia") { "feito" }
      assert_raises(Run::Warning) { @step.perform("Leia") { raise Run::Warning, "nada" } }
      @harness_machine.answer = ->(_call) { raise Errno::ENOENT, "claude" }
      assert_raises(StandardError) { @step.perform("Leia") { flunk } }
    end

    tokens = AccessToken.where(name: @step.signer)
    assert_equal [ 3, true ], [ tokens.count, tokens.all?(&:revoked?) ]
    assert_operator @step.signer, :end_with?, @run.code
  end
end
