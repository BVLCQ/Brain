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
    Run.define :harness_connect, as: :owner_act, in_person: true do
      step(:token, idempotent: true) { |run| Harness::Kinds.work(run) { it.install_token(run.arguments["scopes"]) } }
      step(:mcp, idempotent: true) { |run| Harness::Kinds.work(run) { it.register_server(url: run.arguments["url"]) } }
      step(:cli, idempotent: true) { |run| Harness::Kinds.work(run, &:check_cli) }
      step(:skill, idempotent: true) { |run| Harness::Kinds.work(run, &:install_skill) }
      step(:hook, idempotent: true) { |run| Harness::Kinds.work(run, &:record_connection) }
      step(:test, idempotent: true) { |run| Harness::Kinds.work(run) { it.probe(url: run.arguments["url"]) } }
    end

    Run.define :harness_test, as: :owner_act, in_person: true do
      step(:probe, idempotent: true) { |run| Harness::Kinds.work(run) { it.probe(url: run.arguments["url"]) } }
    end
  end

  # The step's work on its run's harness.
  def work(run)
    harness = Harness.find_by(id: run.arguments["harness"]) or raise Run::Failure, I18n.t("harnesses.refusals.gone")
    yield harness
  rescue Harness::Refused => refused
    raise Run::Failure, message_for(refused)
  end

  def message_for(refused)
    I18n.t(refused.reason, scope: "harnesses.refusals", default: I18n.t("harnesses.refusals.other"))
  end
end
