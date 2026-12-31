# Conectar's and Testar agora's live jobs (F-09, E-12, spec/07 §6): owner acts in person (Run::Kind), whose steps call
# the harness's own (Harness::Connectable). Every step finds its work done when run again, so an interrupted run takes
# up again where it was, and Tentar de novo runs the failed step and the rest.
#
# A refusal reaches the owner in his words, by its reason (`harnesses.refusals`), never with the file it is about or the
# message a program printed (L-07).
#
# Defined when the app is prepared (config/initializers/harnesses.rb), so `Run.start` knows them before anything else
# loads this file.
module Harness::Kinds
  extend self

  def define
    in_the_same_home = ->(arguments, but) { Harness.find_by(id: arguments["harness"])&.busy(but:) }

    Run.define :harness_connect, as: :owner_act, in_person: true, alone: in_the_same_home do
      step(:token, idempotent: true) { |run| Harness::Kinds.write(run, takes: true) { it.install_token(run.arguments["scopes"]) } }
      step(:mcp, idempotent: true) { |run| Harness::Kinds.write(run) { it.register_server(url: run.arguments["url"]) } }
      step(:cli, idempotent: true) { |run| Harness::Kinds.work(run, &:check_cli) }
      step(:skill, idempotent: true) { |run| Harness::Kinds.write(run) { it.install_skill(skills: run.arguments["skills"].to_a) } }
      step(:hook, idempotent: true) { |run| Harness::Kinds.write(run) { it.install_hook(url: run.arguments["url"]); it.record_connection } }
      step(:test, idempotent: true) { |run| Harness::Kinds.work(run) { it.probe(url: run.arguments["url"]) } }
    end

    Run.define :harness_test, as: :owner_act, in_person: true, alone: in_the_same_home do
      step(:probe, idempotent: true) { |run| Harness::Kinds.work(run) { it.probe(url: run.arguments["url"]) } }
    end

    # \"Responder e retomar\" (spec/07 §4, P4-10): the agent's session resumes with the owner's answer, under Brain's
    # restriction (Harness::Session), from the run the question was asked in. One step: the session, what it learned (its
    # own session id, for the next answer) and the permissions it was denied (each a question, as the system). Not
    # idempotent: a run interrupted mid-session stops as failed, and the owner decides whether to resume again. One session
    # has one agent: another resume of it, of this question or of another asked there, waits.
    Run.define :question_resume, as: :owner_act, reads_originals: true, alone: ->(arguments, but) { Question.busy_session(arguments["session"], but:) } do
      step(:agent) { |run| Harness::Kinds.resume(run) }
    end
  end

  # The work of a resumed session on its run: the question's prompt, the session, and what the session learned.
  def resume(run)
    question = Question.find_by!(code: run.arguments["question"])
    harness = run.harness or raise Run::Failure, I18n.t("harnesses.refusals.gone")
    result = Harness::Session.run(harness, prompt: question.resume_prompt(run: run.code), url: run.arguments["url"], session: run.arguments["session"], run:)

    raise Run::Failure, I18n.t(result.timed_out ? "runs.kinds.question_resume.failures.timed_out" : "runs.kinds.question_resume.failures.exit",
      code: result.exit_code) unless result.ok

    run.record_session(result.session)
    Question.record_denials(result.denials, run:)
  rescue Harness::Refused => refused
    raise Run::Failure, message_for(refused)
  end

  # The step's work on its run's harness.
  def work(run)
    harness = Harness.find_by(id: run.arguments["harness"]) or raise Run::Failure, I18n.t("harnesses.refusals.gone")
    yield harness
  rescue Harness::Refused => refused
    raise Run::Failure, message_for(refused)
  end

  # The same, for a step of Conectar that writes: the agent may have left this computer since the step before, or another Brain may have
  # connected it. The step that `takes` the agent is the token's: what comes after it is written only beside this Brain's own.
  def write(run, takes: false)
    work(run) do |harness|
      harness.refuse_when_gone
      harness.refuse_when_taken unless takes
      yield harness
    end
  end

  def message_for(refused)
    I18n.t(refused.reason, scope: "harnesses.refusals", default: I18n.t("harnesses.refusals.other"))
  end
end
