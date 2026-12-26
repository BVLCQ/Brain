require "test_helper"

# The questions loop (D-09, spec/07 §4, P4-10) on the model: who may ask and who may record how an answer was applied;
# the permission question Brain records from a denied permission, and the rule its "liberar sempre" grants; Responder e
# retomar, which answers and starts the run that resumes the agent's session; and what that run does with the session and
# the denials the agent's output carries. In a fake home (FakeHarnessMachine); the agent never runs.
class Question::LoopTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  RESULT = { "type" => "result", "session_id" => SESSION, "permission_denials" => [
    { "tool_name" => "mcp__slack__conversations_history", "tool_input" => { "channel" => "C1" } },
    { "tool_name" => "mcp__slack__slack_send_message", "tool_input" => { "channel" => "C1" } },
    { "tool_name" => "Write", "tool_input" => { "file_path" => "/tmp/x" } }
  ] }.freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    @harness = harnesses(:claude_code)
  end

  test "only an agent, Auto-sync or the system asks; the owner, in person or relayed, never" do
    %i[ agent unattended system ].each do |who|
      question = acting_as(who) { Question.ask(text: "Quem é a marina? (#{who})", options: [ "marina-demo" ], context: [ "TASK-0905" ], kind: "identidade", run: "run-9107", **provenance_of(who)) }
      assert question.newly_asked?, who
      assert_equal who == :unattended ? "unattended" : (who == :system ? "system" : "agent"), question.events.sole.presence
      assert_equal "run-9107", question.run
    end
    %i[ owner relay ].each do |who|
      error = assert_raises(Brain::Error::Validation) { acting_as(who) { Question.ask(text: "Quem é a marina?", **provenance_of(who)) } }
      assert_includes error.message, "só o agente pergunta", who
    end
    assert_no_difference -> { Question.count } do
      %i[ owner relay ].each { |who| acting_as(who) { Question.ask(text: "Quem é a marina?") rescue nil } }
    end
  end

  test "drops an agent's allow rule and its liberar sempre option, and keeps the system's; asks again with the same text as the same open question" do
    planted = acting_as(:agent) do
      Question.ask(text: "O agente não pôde usar Bash (git status --short). Liberar sempre?", options: [ "liberar sempre", "não liberar" ],
        context: [ "allow:Bash(git:*)", "TASK-0905" ], kind: "permissao", **provenance_of(:agent))
    end
    assert_equal [ "não liberar" ], planted.options
    assert_equal [ "TASK-0905" ], planted.context
    assert_nil planted.allow_rule, "an agent's question grants nothing"
    unattended = acting_as(:unattended) { Question.ask(text: "Liberar?", options: [ "liberar sempre" ], context: [ "allow:Read" ], **provenance_of(:unattended)) }
    assert_equal [], unattended.options
    assert_equal [], unattended.context

    recorded = acting_as(:system) { Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: "git status --short") ], run: runs(:resumed_agent)) }.sole
    assert_equal [ "allow:Bash(git:*)" ], recorded.context
    assert_equal "Bash(git:*)", recorded.allow_rule
    assert_equal [ "liberar sempre", "não liberar" ], recorded.options
    assert_equal "permissao", recorded.kind
    assert_equal "run-9107", recorded.run
    assert_equal [ "system", "observado", "run-9107" ], [ recorded.events.sole.actor_kind, recorded.prov, recorded.source ]

    again = acting_as(:agent) { Question.ask(text: "O agente não pôde usar Bash (git status --short). Liberar sempre?", options: [ "x" ], context: [ "allow:Bash(git:*)", "TASK-0905" ], **provenance_of(:agent)) }
    assert_not again.newly_asked?, "the same text and context: the open one, nothing new"
  end

  test "refuses a run id that is not one" do
    [ "x" * 101, "run-9107\u2028", "run-\u0085", "a\u2029b" ].each do |run|
      error = assert_raises(Brain::Error::Validation, run.inspect) { acting_as(:agent) { Question.ask(text: "Quem?", run:) } }
      assert_includes error.message, "run deve ser o id de uma rodada"
    end
    assert_equal "qualquer-coisa", acting_as(:agent) { Question.ask(text: "Quem é a marina?", run: "qualquer-coisa", **provenance_of(:agent)) }.run,
      "any short text is taken: the resume judges it"
  end

  test "only an agent, Auto-sync or the system records how an answer was applied, and only an answered question" do
    answered = -> { Question.find_by!(code: "ASK-0905") }
    %i[ agent unattended system ].each do |who|
      question = answered.call
      question.update_columns(status: "respondida", how: nil)
      acting_as(who) { question.apply(how: "Liguei a sonia-demo.", **provenance_of(who)) }
      assert_equal [ "aplicada", "Liguei a sonia-demo." ], [ question.status, question.how ], who
      assert_equal :irreversible, question.events.find_by!(action: "question_applied").undo_state
    end
    %i[ owner relay ].each do |who|
      error = assert_raises(Brain::Error::Validation) { acting_as(who) { answered.call.apply(how: "x", **provenance_of(who)) } }
      assert_includes error.message, "quem registra o efeito é o agente", who
    end
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { questions(:empreiteiro).apply(how: "x", **provenance_of(:agent)) } }
    assert_includes error.message, "só pergunta respondida pode ser aplicada"
    error = assert_raises(Brain::Error::Validation) { acting_as(:agent) { answered.call.update_columns(status: "respondida"); answered.call.apply(how: "  ", **provenance_of(:agent)) } }
    assert_includes error.message, "diga como a resposta foi aplicada"
  end

  test "knows whether a question can be resumed: its run holds a session of a connected, restrictable agent" do
    assert questions(:github_issue).resumable?
    assert_equal runs(:resumed_agent), questions(:github_issue).run_record

    bare = acting_as(:agent) { Question.ask(text: "Sem run?", **provenance_of(:agent)) }
    assert_not bare.resumable?, "asked in the owner's own session"
    no_session = acting_as(:agent) { Question.ask(text: "Com run sem sessão?", run: "run-9101", **provenance_of(:agent)) }
    assert_not no_session.resumable?, "the run gave no session"
    gone = acting_as(:agent) { Question.ask(text: "Run que foi embora?", run: "run-999999", **provenance_of(:agent)) }
    assert_not gone.resumable?

    questions(:github_issue).update_column(:run, "run-9107")
    @harness.update_columns(mcp_registered: false, cli_installed: false, skill_installed: false)
    assert_not questions(:github_issue).reload.resumable?, "the agent is not connected any more"
    @harness.update_columns(mcp_registered: true, agent_kind: "codex")
    assert_not questions(:github_issue).resumable?, "Codex cannot be restricted"
  end

  test "resumes for the owner in person or relayed, answering an open question and starting the run with the session" do
    %i[ owner relay ].each do |who|
      question = questions(:github_issue)
      question.update_columns(status: "aberta", answer: nil)
      run = nil
      assert_difference -> { Run.where(kind: "question_resume").count } => 1 do
        run = acting_as(who) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000", **provenance_of(who)) }
      end

      assert_equal [ "respondida", "não liberar", false ], [ question.status, question.answer, question.free ]
      assert_equal %w[ question_answered run_launched ], Event.order(:id).last(2).map(&:action)
      assert_equal "question_resume", run.kind
      assert_equal [ "ASK-0904", @harness.id, SESSION, "http://127.0.0.1:3000" ], run.arguments.values_at("question", "harness", "session", "url")
      assert_not run.arguments.key?("prompt"), "the owner's answer lives on the question alone"
      assert_equal run.presence, who == :owner ? "owner" : "agent"
      assert_enqueued_with job: Run::ExecutionJob
      run.update!(status: "concluido")
    end
  end

  test "resumes an answered question with the answer it has, and refuses one applied, dropped or without a session" do
    answered = questions(:github_issue)
    answered.update_columns(status: "respondida", answer: "não liberar")
    run = acting_as(:owner) { answered.resume(answer: nil, url: "http://127.0.0.1:3000") }
    assert_equal "question_resume", run.kind
    assert_equal "não liberar", answered.answer
    assert_equal %w[ run_launched ], Event.order(:id).last(1).map(&:action), "nothing new on the question"

    %w[ aplicada descartada ].each do |status|
      answered.update_columns(status:)
      error = assert_raises(Brain::Error::Validation, status) { acting_as(:owner) { answered.resume(url: "http://127.0.0.1:3000") } }
      assert_includes error.message, "só pergunta aberta ou respondida pode ser retomada"
    end
    own = questions(:empreiteiro)
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { own.resume(answer: "caio-demo", url: "http://127.0.0.1:3000") } }
    assert_includes error.message, "não tem uma sessão do agente para retomar"
    assert_equal "aberta", own.status, "nothing answered"
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { questions(:github_issue).update_columns(status: "aberta"); questions(:github_issue).resume(answer: "  ", url: "http://127.0.0.1:3000") } }
    assert_includes error.message, "resposta vazia"
  end

  test "never resumes for an agent alone or Auto-sync, and records nothing" do
    question = questions(:github_issue)
    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000") } }
    assert_includes error.message, "quem responde é o dono"
    error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000") } }
    assert_equal "aberta", question.status
    assert_no_difference -> { Run.count } do
      acting_as(:agent) { question.resume(url: "http://127.0.0.1:3000") rescue nil }
      acting_as(:unattended) { question.resume(url: "http://127.0.0.1:3000") rescue nil }
    end
  end

  test "grants the rule only from a permission question Brain recorded, on liberar sempre, and takes it back on the retraction" do
    question = questions(:github_issue)
    acting_as(:owner) { question.respond(answer: "liberar sempre") }
    assert_equal [ "mcp__github__get_issue" ], @harness.allow_rules
    assert_equal "mcp__github__get_issue", question.events.find_by!(action: "question_answered").particulars["rule"]
    assert_equal 0o600, File.stat(@harness.rules_file.path).mode & 0o777

    acting_as(:owner) { question.retract_answer(reason: "cliquei errado") }
    assert_equal [], @harness.allow_rules, "the undo of the answer takes the rule back"

    acting_as(:owner) { question.events.find_by!(action: "question_answer_retracted").undo }
    assert_equal [ "respondida", [] ], [ question.reload.status, @harness.allow_rules ], "the answer comes back, the permission does not"
  end

  # `git status` and `git log` are two questions and one rule: it leaves with the last answer that grants it.
  test "takes a rule back only with the last of his answers that granted it, and never one the agent had from elsewhere" do
    asked = ->(command) { Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: command) ], run: runs(:resumed_agent)).sole }
    first, second = asked.("git status"), asked.("git log")
    acting_as(:owner) { [ first, second ].each { it.respond(answer: "liberar sempre") } }

    acting_as(:owner) { first.retract_answer(reason: "me enganei") }
    assert_equal [ "Bash(git:*)" ], @harness.allow_rules
    acting_as(:owner) { second.retract_answer(reason: "me enganei") }
    assert_empty @harness.allow_rules

    # Another agent was granted the same rule by an answer: it says nothing of where this one had it from.
    other = Harness.create!(slug: "codex", name: "Codex", agent_kind: "codex")
    run = runs(:resumed_agent).dup.tap { it.update!(arguments: it.arguments.merge("harness" => other.id)) }
    theirs = Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: "ls -1") ], run:).sole
    acting_as(:owner) { theirs.respond(answer: "liberar sempre") }

    @harness.rules_file.add("Bash(ls:*)")
    listed = asked.("ls -la")
    acting_as(:owner) { listed.respond(answer: "liberar sempre"); listed.retract_answer(reason: "me enganei") }
    assert_equal [ "Bash(ls:*)" ], @harness.allow_rules
  end

  test "says in words what each shape of rule lets the agent do" do
    { "Bash(git:*)" => "todo comando git, não só o que foi negado, inclusive git push", "Bash(/usr/bin/gh:*)" => "todo comando “/usr/bin/gh”, não só o que foi negado, inclusive gh pr merge",
      "Bash(./bin/rails test:*)" => "todo comando “./bin/rails test”, com qualquer argumento, não só o que foi negado", "Bash(./gh:*)" => "todo comando “./gh”, com qualquer argumento, não só o que foi negado", "mcp__github__get_issue" => "só a ferramenta get_issue do servidor github, com qualquer conteúdo",
      "Read" => "a ferramenta Read, em qualquer arquivo que ele alcance" }.each do |rule, words|
      assert_equal "Libera sempre para o Codex, sem perguntar de novo: #{words} (regra #{Gate::Line.id(Harness::AllowRule.judge(rule))})", Question::Grant.new(rule:, kind: "codex").given.to_s
    end
  end

  test "grants nothing on another answer, from another kind, or from a rule Brain refuses" do
    question = questions(:github_issue)
    acting_as(:owner) { question.respond(answer: "não liberar") }
    assert_equal [], @harness.allow_rules
    assert_nil question.events.find_by!(action: "question_answered").particulars["rule"]
    acting_as(:owner) { question.retract_answer(reason: "x") }

    [ [ "identidade", "allow:Bash(sh:*)" ], [ "outro", "allow:Bash(git:*)" ], [ "permissao", "allow:Write" ], [ "permissao", "allow:mcp__slack__slack_send_message" ] ].each do |kind, rule|
      question.update_columns(kind:, context: [ rule ])
      acting_as(:owner) { question.respond(answer: "liberar sempre") }
      assert_equal [], @harness.allow_rules, "#{kind} with #{rule}"
      acting_as(:owner) { question.retract_answer(reason: "x") }
    end
  end

  test "records each denied permission once as a question of kind permissao, telling the ones that write outside, and asks as the system" do
    denials = Harness::Session::Output.read(Memory::Runtime::Machine::Result.new(ok: true, out: JSON.generate(RESULT), code: 0, timed_out: false)).denials
    recorded = nil
    assert_difference -> { Question.count } => 3 do
      recorded = acting_as(:owner) { Question.record_denials(denials + denials, run: runs(:resumed_agent)) }
    end
    assert_equal 3, recorded.map(&:code).uniq.size, "each denial once: the second time answers the open ones"

    slack, write, external = recorded
    assert_equal "permissao", slack.kind
    assert_equal "O agente não pôde usar mcp__slack__conversations_history (sem detalhe). Liberar sempre?", slack.text
    assert_equal [ "liberar sempre", "não liberar" ], slack.options
    assert_equal [ "allow:mcp__slack__conversations_history" ], slack.context
    assert_equal "mcp__slack__conversations_history", slack.allow_rule
    assert_equal "entendi", external.options.sole, "a write to the outside world is told, not offered"
    assert_equal [], external.context
    assert_match(/não é liberado por aqui/, external.text)
    assert_equal "entendi", write.options.sole, "Write is refused"
    assert_nil write.allow_rule
    [ slack, write, external ].each do |question|
      assert_equal [ "run-9107", "observado", "run-9107", "system" ], [ question.run, question.prov, question.source, question.events.sole.actor_kind ]
      assert question.resumable?
    end

    again = acting_as(:owner) { Question.record_denials(denials, run: runs(:resumed_agent)) }
    assert_equal recorded.map(&:code).uniq, again.map(&:code), "again: the open ones, nothing new"
    assert again.none?(&:newly_asked?)
    assert_empty acting_as(:owner) { Question.record_denials([], run: runs(:resumed_agent)) }
  end

  test "the resume run runs the agent restricted with the session, keeps the session it gave, and records its denials" do
    question = questions(:github_issue)
    new_session = "b1c2d3e4-aaaa-4bbb-8ccc-d5e6f7a8b9c0"
    @machine.answer = ->(call) {
      assert_equal [ "--resume", SESSION ], call.argv.last(2)
      FakeHarnessMachine::Result.new(ok: true, out: JSON.generate(RESULT.merge("session_id" => new_session, "permission_denials" => RESULT["permission_denials"].first(1))), code: 0, timed_out: false)
    }
    run = acting_as(:owner) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000") }

    assert_difference -> { Question.count } => 1 do
      perform_enqueued_jobs
    end

    run.reload
    assert run.succeeded?, run.steps.map(&:message).inspect
    assert_equal %w[ agent ], run.steps.map(&:key)
    assert_equal new_session, run.session, "the resumed session's own id, for the next answer"
    prompt = @machine.calls.sole.argv[2]
    assert_includes prompt, "ASK-0904"
    assert_includes prompt, "não liberar"
    assert_includes prompt, "run-#{run.id}"
    assert_includes prompt, "brain_review.applied"
    assert_not_includes prompt, "run-9107", "the agent is told the new run's id"
    denial = Question.order(:id).last
    assert_equal "run-#{run.id}", denial.run
    assert denial.resumable?
  end

  test "the resume run fails in plain words when the agent times out or does not exit cleanly, and keeps the answer" do
    question = questions(:github_issue)
    [ [ { timed_out: true }, /não respondeu a tempo/ ], [ { code: 1 }, /parou antes de aplicar/ ] ].each do |outcome, words|
      question.update_columns(status: "aberta", answer: nil)
      @machine.answer = ->(_call) { FakeHarnessMachine::Result.new(ok: false, out: "", code: outcome[:code], timed_out: outcome[:timed_out] || false) }
      run = acting_as(:owner) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000") }
      assert_no_difference(-> { Question.count }) { perform_enqueued_jobs }

      assert run.reload.failed?, outcome.inspect
      assert_match words, run.steps.sole.message
      assert_equal "respondida", question.reload.status, "the answer stays for the next round"
      assert_equal SESSION, run.session, "nothing new was learned of the session"
    end
  end

  test "the resume run fails with the reason's words when the agent cannot run, and keeps the answer" do
    question = questions(:github_issue)
    @machine.path = ""
    run = acting_as(:owner) { question.resume(answer: "não liberar", url: "http://127.0.0.1:3000") }
    perform_enqueued_jobs

    assert run.reload.failed?
    assert_match(/programa deste agente não está/, run.steps.sole.message)
    assert_equal "respondida", question.reload.status
  end
end
