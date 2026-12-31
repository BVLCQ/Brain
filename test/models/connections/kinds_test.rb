require "test_helper"

# The probe's live job (P6-01a, E-12, spec/06 §4): the owner's in person, in a fake home (FakeHarnessMachine), whose
# answer stands in for the agent. The run carries no tool at all (no --allowedTools, dontAsk), asks the question,
# stores the answer as data — ok with the tools, falhou with Brain's words — and fails in the owner's words, so
# Tentar de novo retries it. An agent, an agent relaying the owner and an unattended run never probe (D-10).
class Connections::KindsTest < ActiveSupport::TestCase
  include ConnectedAgent

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
  end

  test "probes: asks the question with no tool allowed, and stores the answer as data" do
    connect_agent
    @machine.answer = ->(_call) { probe_result(%(Claro:\n\n{"tools": [ {"name": "mcp__claude_ai_Google_Calendar__create_event",
      "inputs": ["summary", "startTime"]}, {"name": "mcp__claude_ai_Google_Drive__create_file", "inputs": ["title"]} ]})) }

    assert_difference -> { Connections::Probe.count }, 1 do
      acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
      perform_enqueued_jobs
    end

    probe = Connections::Probe.latest("google")
    assert probe.ok?
    assert_equal [ "mcp__claude_ai_Google_Calendar__create_event", "mcp__claude_ai_Google_Drive__create_file" ], probe.tool_names

    call = @machine.calls.last
    assert_allowed_nothing(call)
    assert_includes call.argv, Connections::Probe.prompt.lines.first.strip
  end

  test "loads his connectors to be asked about, and hands and hides none of Google's tools: no strict flag, what publishes alone refused by name, no Brain, no hook" do
    connect_agent
    program = @machine.install_program("claude-code")
    config = nil
    @machine.answer = ->(call) { config = JSON.parse(File.read(File.join(call.chdir, "brain-mcp.json"))); probe_result(%({"tools": [{"name": "mcp__claude_ai_Google_Drive__create_file"}]})) }
    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs

    call = @machine.calls.last
    assert_equal [ program, "-p", Connections::Probe.prompt, "--output-format", "json", "--setting-sources=", "--mcp-config", File.join(call.chdir, "brain-mcp.json"), "--tools", "",
      "--disallowedTools", *Harness::Restriction::PUBLISHERS, "--settings", '{"disableAllHooks":true,"enableArtifact":false}', "--permission-mode", "dontAsk" ], call.argv
    assert_equal({ "mcpServers" => {} }, config)
    named = Brain::Extensions.registry.entries(:door).flat_map { it.attributes[:tools].to_a } + Source::Kind.find("gmail").tools_for("claude-code")
    assert_empty named.select { |tool| Harness::Restriction::PUBLISHERS.any? { File.fnmatch?(it, tool) } }, "none it is asked about is hidden from it"
  end

  test "an answer with no tool is no answer: the run fails, and says what it means and what to do" do
    connect_agent
    @machine.answer = ->(_call) { probe_result(%({"tools": []})) }
    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs

    run = Run.find_by(kind: "connection_probe")
    assert run.failed?
    assert_match(/não viu nenhuma ferramenta do Google.*Veja, no próprio agente.*sonde de novo/m, run.steps.last.message)
    assert_equal [ "falhou", run.steps.last.message ], Connections::Probe.latest("google").then { [ it.status, it.message ] }
  end

  test "a malformed answer stores a falhou row and fails the run in Brain's words" do
    connect_agent
    @machine.answer = ->(_call) { probe_result("Não sei listar isso, mas vou contar o que fiz ontem no mercado…") }

    assert_difference -> { Connections::Probe.count }, 1 do
      acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
      perform_enqueued_jobs
    end

    assert Connections::Probe.latest("google").status == "falhou"
    run = Run.find_by(kind: "connection_probe")
    assert run.failed?
    assert_equal I18n.t("connections.probe.failures.unreadable"), run.steps.last.message
    assert_not_includes run.steps.last.message, "mercado", "Brain's words, never what the agent printed"
    assert run.retryable?, "a failed probe retries"
  end

  test "a run that times out or cannot be restricted fails, and stores nothing" do
    connect_agent
    @machine.answer = ->(_call) { FakeHarnessMachine::SILENT }

    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs
    run = Run.find_by(kind: "connection_probe")

    assert run.failed?
    assert_equal I18n.t("connections.probe.failures.timed_out"), run.steps.last.message
    assert_no_difference -> { Connections::Probe.count } do
      acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
      perform_enqueued_jobs
    end
  end

  test "with no agent Brain can restrict, the run fails before anything starts" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs
    run = Run.find_by(kind: "connection_probe")

    assert run.failed?
    assert_equal "Nenhum agente conectado em Agentes", run.steps.last.message
    assert_empty Connections::Probe.where(connection: "google")
    assert_empty @machine.calls.select { it.argv.first.end_with?("/claude") }
  end

  test "only the owner in person probes: an agent, one relaying him and an unattended run never do" do
    connect_agent

    acting_as(:agent) do
      assert_raises(Brain::Error::GateRequired) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    end

    Current.set(presence: "agent", actor_name: "claude-code", quote: "ok") do
      error = assert_raises(Brain::Error::ForbiddenPresence) { Run.start(:connection_probe, arguments: { connection: "google" }) }
      assert_match(/é só seu, na sua sessão/, error.message)
    end

    acting_as(:unattended) do
      assert_raises(Brain::Error::ForbiddenPresence) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    end

    assert_empty Run.where(kind: "connection_probe")
    assert_empty @machine.calls.select { it.argv.first.end_with?("/claude") }, "nothing started"
  end

  test "asks the agent that can answer with no tool, though one that cannot was connected first (P8-04d)" do
    Harness.delete_all
    connect_agent("hermes")
    connect_agent
    @machine.answer = ->(_call) { probe_result(%({"tools": [{"name": "mcp__claude_ai_Google_Drive__create_file"}]})) }
    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs

    assert Run.find_by(kind: "connection_probe").succeeded?
    assert_predicate Connections::Probe.latest("google"), :ok?
    assert_equal "Claude Code", Connections::Probe.latest("google").harness.name
  end

  test "says why, when the only agent connected is one that cannot answer (P8-04d)" do
    Harness.delete_all
    connect_agent("codex")
    acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
    perform_enqueued_jobs
    message = Run.find_by(kind: "connection_probe").steps.last.message
    assert_match(/Codex está conectado, mas/, message)
    assert_no_match(/nenhum agente/i, message)
  end

  test "with only a hermes connected, the probe run refuses before anything starts, in Brain's words (P6-01a)" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    connect_agent("hermes")

    assert_no_difference -> { Connections::Probe.count } do
      acting_as(:owner) { Run.start(:connection_probe, arguments: { connection: "google" }) }
      perform_enqueued_jobs
    end

    run = Run.find_by(kind: "connection_probe")
    assert run.failed?
    assert_match(/Hermes está conectado, mas .*sem dar nenhuma ferramenta/, run.steps.last.message,
      "a harness that cannot run tool-less yet is refused, never a probe that mounts Brain's tools")
    assert_empty @machine.calls.select { it.argv.first.end_with?("/hermes") }, "nothing ran"
  end

  test "start_probe starts one run and answers nil while a probe is unfinished, judging it inside the start's transaction" do
    run = acting_as(:owner) { Connections::Kinds.start_probe }
    assert_equal "connection_probe", run.kind
    assert run.queued?

    assert_nil acting_as(:owner) { Connections::Kinds.start_probe }, "a second press starts nothing"
    assert_equal 1, Run.where(kind: "connection_probe").count

    acting_as(:owner) { run.update!(status: Run::STATUSES[:failed]) }
    assert acting_as(:owner) { Connections::Kinds.start_probe }.queued?, "once the first ended, Sondar starts again"
  end

  private
    def probe_result(answer)
      document = { "type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d",
        "is_error" => false, "permission_denials" => [], "result" => answer }
      FakeHarnessMachine::Result.new(ok: true, out: JSON.pretty_generate(document), code: 0, timed_out: false)
    end

    # The probe's restriction: no --allowedTools at all, dontAsk, and never a bypass flag.
    def assert_allowed_nothing(call)
      assert_not_includes call.argv, "--allowedTools"
      assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
      assert_empty call.argv.grep(/\A--(tools|allowedTools)\z/) - [ "--tools" ]
      assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    end
end
