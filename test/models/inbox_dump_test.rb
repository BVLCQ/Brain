require "test_helper"

# "Pedir ao agente agora" (P4-11b; spec/07 §2 with §5's limits): the inbox's dump as one restricted agent step — the
# same limits as the round's, the pipeline's prompt, an empty inbox said and skipped, no agent as the round's warning
# (G-06), the session and its denials recorded as P4-10 does, the run's own unattended token revoked with the step, and
# the words ending on what is left in the inbox. Who may start it is the kind's class (ADR-0003). In a fake home
# (FakeHarnessMachine), whose answer stands in for the agent.
class InboxDumpTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, ConnectedAgent

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  DENIED = { "tool_name" => "mcp__slack__read_channel", "tool_input" => { "channel" => "C0123" } }.freeze

  test "defines the dump as one agent step speaking as the system, the owner's act to start" do
    kind = Run.kinds.fetch("inbox_dump")

    assert_not kind.isolated?
    assert kind.system_voice?
    assert_not kind.in_person?
    assert_equal "owner_act", kind.as
    assert_equal %w[ agent ], kind.steps.map(&:key)
    assert_equal [ false ], kind.steps.map(&:idempotent), "a session may not run again after a crash in its middle"
    assert_equal "Processamento da caixa de entrada", kind.title
    assert_equal "Agente", kind.label("agent")
  end

  test "starts for the owner and for a relay with his words, never for an agent alone or an unattended run" do
    run = acting_as(:owner) { InboxDump.start_now }

    assert_equal "inbox_dump", run.kind
    assert_equal [ "owner", "owner" ], [ run.presence, run.actor_kind ]
    assert_enqueued_with job: Run::ExecutionJob, args: [ run ]

    run.update!(status: Run::STATUSES[:succeeded])
    acting_as(:relay) { InboxDump.start_now }
    assert_equal [ "agent", "pode registrar" ], Run.where(kind: InboxDump::KIND).last.then { [ it.presence, it.quote ] }
    Run.where(kind: InboxDump::KIND).last.update!(status: Run::STATUSES[:succeeded])

    acting_as(:agent) { assert_raises(Brain::Error::GateRequired) { InboxDump.start_now } }
    acting_as(:unattended) { assert_raises(Brain::Error::ForbiddenPresence) { InboxDump.start_now } }
    assert_equal 2, Run.where(kind: InboxDump::KIND).count
  end

  test "refuses a second dump while one is under way, and lets one start once the other ended" do
    run = acting_as(:owner) { InboxDump.start_now }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { InboxDump.start_now } }
    assert_equal "O agente já está na caixa de entrada: espere ele terminar.", error.message

    run.update!(status: Run::STATUSES[:succeeded])
    assert_nil InboxDump.active
    acting_as(:owner) { InboxDump.start_now }
    assert_equal 2, Run.where(kind: InboxDump::KIND).count
  end

  test "waits for a canceled dump's agent, which works until its step ends" do
    run = acting_as(:owner) { InboxDump.start_now }
    Run::Lock.hold(run) do
      acting_as(:owner) { run.cancel }
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { InboxDump.start_now } }
    end
    assert acting_as(:owner) { InboxDump.start_now }
  end

  test "the reader's fresh dump is one that ended within the news window, however it ended" do
    run = acting_as(:owner) { InboxDump.start_now }
    run.update!(status: Run::STATUSES[:failed], updated_at: 2.hours.ago)
    assert_nil InboxDump.ended_within(InboxDump::NEWS_WINDOW), "a dump past the window is not news, however it ended"

    run.update!(updated_at: 30.minutes.ago)
    assert_equal run.id, InboxDump.ended_within(InboxDump::NEWS_WINDOW).id,
      "a failed dump has no finished_at: its last change stands for the end"

    run.update!(status: Run::STATUSES[:succeeded], finished_at: 30.minutes.ago)
    assert_equal run.id, InboxDump.ended_within(InboxDump::NEWS_WINDOW).id
    run.update!(finished_at: 2.hours.ago)
    assert_nil InboxDump.ended_within(InboxDump::NEWS_WINDOW)
  end

  test "skips with a word when the inbox is empty" do
    # The fixtures' originals leave the inbox, as artifact_write and the archive would leave them.
    Original.inbox.find_each { it.update!(status: "processed") }
    run = acting_as(:owner) { InboxDump.start_now }

    assert_nothing_raised { run.execute_now }

    run.reload
    assert run.succeeded?
    assert_equal [ "pulado", "A caixa de entrada está vazia: nada a processar agora." ],
      run.steps.sole.then { [ it.state, it.message ] }
    assert_empty @harness_machine&.calls.to_a, "no agent started for nothing"
  end

  test "warns with the round's words when no agent can run, and nothing starts" do
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false)
    run = acting_as(:owner) { InboxDump.start_now }
    run.execute_now

    assert run.reload.succeeded?
    assert_equal [ "aviso", "agente indisponível: nenhum agente conectado em Agentes" ],
      run.steps.sole.then { [ it.state, it.message ] }
  end

  test "runs the agent on dump under the restriction, with the run's own unattended token, and ends on what is left in the inbox" do
    @harness_machine.install_program("claude-code")
    connect_agent
    waiting = Original.inbox.to_a
    assert waiting.any?, "the fixtures carry originals in the inbox"
    seen = {}
    @harness_machine.answer = ->(call) {
      config = JSON.parse(File.read(File.join(call.chdir, "brain-mcp.json")))
      seen[:token] = File.read(File.join(call.chdir, Harness::Session::TOKEN_FILE)).strip
      seen[:mode] = File.stat(File.join(call.chdir, Harness::Session::TOKEN_FILE)).mode & 0o777
      seen[:config_token_file] = config.dig("mcpServers", "brain3", "args").last
      seen[:prompt] = call.argv[2]
      agent_result
    }
    run = acting_as(:owner) { InboxDump.start_now }
    run.execute_now

    run.reload
    assert run.succeeded?, run.steps.map { [ it.key, it.state, it.message ] }.inspect
    assert_equal [ "feito", I18n.t("inbox_dump.agent.done", count: waiting.size) ],
      run.steps.sole.then { [ it.state, it.message ] }
    assert_equal SESSION, run.session
    assert_equal harnesses(:claude_code).id, run.harness.id
    assert_includes seen[:prompt], "esteira da caixa de entrada"
    assert_includes seen[:prompt], "prompts/get"
    assert_match(/com run run-#{run.id}\.\z/, seen[:prompt])
    assert_operator seen[:prompt].length, :<=, Harness::Restriction::PROMPT_MAX
    token = AccessToken.find_by!(name: "Caixa de entrada run-#{run.id}")
    assert_equal [ "unattended", %w[ read write ], true ], [ token.presence, token.scopes, token.revoked? ]
    assert_equal token.token_digest, AccessToken.digest(seen[:token])
    assert_equal 0o600, seen[:mode]
    assert_match(%r{/agents-work/\h{16}/run\.token\z}, seen[:config_token_file])

    call = @harness_machine.calls.find { it.argv.first.end_with?("/claude") }
    assert call.argv.none? { it.match?(/skip-permissions|yolo|full-auto|bypass|force/i) }
    assert_equal [ "--permission-mode", "dontAsk" ], call.argv.last(2)
    assert call.chdir.start_with?(@harness_machine.root.to_s)
  end

  test "ends on an empty inbox when the agent processed the last original, and on the denials it left as questions" do
    @harness_machine.install_program("claude-code")
    connect_agent
    @harness_machine.answer = ->(_call) {
      Original.inbox.find_each { it.update!(status: "processed") } # as artifact_write and the archive would
      agent_result
    }
    run = acting_as(:owner) { InboxDump.start_now }.tap(&:execute_now)
    assert_equal [ "feito", "O agente rodou na caixa de entrada; a caixa ficou vazia." ],
      run.reload.steps.sole.then { [ it.state, it.message ] }
    assert_equal 0, Original.inbox.count, "the inbox the answer emptied stays empty"

    # The second dump has something to process again: one original back in the inbox, as its undo would put it.
    Original.find_by!(status: "processed").update!(status: "inbox")
    @harness_machine.answer = ->(_call) { agent_result(denials: [ DENIED ]) }
    run = acting_as(:owner) { InboxDump.start_now }
    assert_nothing_raised { run.execute_now }
    assert_equal [ "pergunta", "O agente rodou e deixou 1 pergunta para você na Revisão." ],
      run.reload.steps.sole.then { [ it.state, it.message ] }
    assert_equal [ "run-#{run.id}" ], Question.where(kind: "permissao", run: run.code).pluck(:run)
  end

  test "fails in plain words when the agent times out or does not exit, revoking the token all the same" do
    @harness_machine.install_program("claude-code")
    connect_agent

    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    run = acting_as(:owner) { InboxDump.start_now }.tap(&:execute_now)
    assert_equal [ "falhou", "O agente não respondeu a tempo. O que ele gravou fica; peça de novo." ],
      run.reload.steps.sole.then { [ it.state, it.message ] }
    assert run.failed?
    assert AccessToken.find_by!(name: "Caixa de entrada run-#{run.id}").revoked?

    @harness_machine.answer = ->(_call) { agent_result(ok: false) }
    run = acting_as(:owner) { InboxDump.start_now }.tap(&:execute_now)
    assert_equal "O agente parou antes do fim. O que ele gravou fica; peça de novo.", run.reload.steps.sole.message
    assert_nil run.session, "a failed run grants nothing, whatever it printed"
    assert AccessToken.find_by!(name: "Caixa de entrada run-#{run.id}").revoked?
  end

  test "fails with the owner's words for a refusal on the way" do
    @harness_machine.install_program("claude-code")
    connect_agent
    @harness_machine.path = ""

    run = acting_as(:owner) { InboxDump.start_now }.tap(&:execute_now)

    assert_equal [ "falhou", "O programa deste agente não está nesta máquina. Instale-o ou conecte outro agente." ],
      run.reload.steps.sole.then { [ it.state, it.message ] }
    assert_empty @harness_machine.calls.select { it.argv.first.end_with?("/claude") }
    assert AccessToken.find_by!(name: "Caixa de entrada run-#{run.id}").revoked?
  end

  private
    def agent_result(denials: [], session: SESSION, ok: true, timed_out: false)
      document = { "type" => "result", "subtype" => "success", "session_id" => session, "is_error" => !ok, "permission_denials" => denials }
      FakeHarnessMachine::Result.new(ok:, out: JSON.pretty_generate(document), code: ok ? 0 : 1, timed_out:)
    end
end
