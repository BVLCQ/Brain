# Kinds of live job for the tests (P3-06), beside the app's fake `demo` (an owner act): the same three steps as a fact,
# as a door, and with a second step that is not idempotent. What a step does comes from its run's arguments, so one
# test asks for a failure, a crash, an unexpected error or a cancel at the step it names:
#
# - "fail" names a step that raises Run::Failure with "message" while the run's attempts are at most "fail_attempts" (1);
# - "crash" names a step that dies halfway the first time, as a killed process does: Crash is no StandardError, so
#   nothing in Run rescues it, and the step stays journaled as running;
# - "error" names a step that raises an unexpected error whose message is markup;
# - "cancel" names a step whose work cancels its own run, before anything else it does (so a step may cancel, then fail).
#
# Each call is counted, with the voice it ran under, so a test can tell a step that ran twice from one that did not.
module RunKinds
  class Crash < Exception; end # rubocop:disable Lint/InheritException

  CALLS = []

  extend self

  def work(run, key)
    CALLS << [ run.id, key, Current.voice ]
    arguments = run.arguments
    run.cancel if arguments["cancel"] == key

    if arguments["crash"] == key && calls(run, key) == 1
      raise Crash, "the process died during #{key}"
    elsif arguments["error"] == key
      raise ArgumentError, "<b>interno</b> #{key}"
    elsif arguments["fail"] == key && run.attempts <= arguments.fetch("fail_attempts", 1)
      raise Run::Failure, arguments.fetch("message", "A fonte de teste não respondeu.")
    elsif arguments["skip"] == key
      raise Run::Skipped, arguments.fetch("message", "Nada a fazer aqui.")
    elsif arguments["warn"] == key
      raise Run::Warning, arguments.fetch("message", "Sem agente.")
    elsif arguments["ask"] == key
      raise Run::Ask, arguments.fetch("message", "Uma pergunta para você.")
    elsif arguments["result"] == key
      "Feito: #{key}"
    end
  end

  def calls(run, key = nil)
    CALLS.count { |id, step| id == run.id && (key.nil? || step == key) }
  end

  def voices(run)
    CALLS.select { |id, _| id == run.id }.map(&:last)
  end

  { test_fact: [ :fact, true ], test_door: [ :door, true ], test_once: [ :fact, false ] }.each do |name, (kind, idempotent)|
    Run.define name, as: kind do
      step(:one, idempotent: true) { |run| RunKinds.work(run, "one") }
      step(:two, idempotent:) { |run| RunKinds.work(run, "two") }
      step(:three, idempotent: true) { |run| RunKinds.work(run, "three") }
    end
  end

  # An owner act only the owner starts, retries and resumes in his own session (Run::Kind's `in_person`).
  Run.define :test_in_person, as: :owner_act, in_person: true do
    step(:one, idempotent: true) { |run| RunKinds.work(run, "one") }
    step(:two, idempotent: true) { |run| RunKinds.work(run, "two") }
    step(:three, idempotent: true) { |run| RunKinds.work(run, "three") }
  end

  # An isolated routine (Auto-sync's shape): a failed step is recorded and the run goes on, the steps speak as the system
  # whoever started it, the second step may not run again after a crash, and the third belongs to an extension.
  Run.define :test_isolated, as: :fact, isolated: true, voice: :system do
    step(:one, idempotent: true) { |run| RunKinds.work(run, "one") }
    step(:two) { |run| RunKinds.work(run, "two") }
    step(:three, idempotent: true, owner: "git_repos") { |run| RunKinds.work(run, "three") }
  end
end

# Their words, for the tests alone, stored once the app's are loaded.
I18n.t("runs.unknown_kind")
I18n.backend.store_translations :"pt-BR", runs: { kinds: %w[ test_fact test_door test_once test_in_person test_isolated ].index_with do |name|
  { title: "Job de teste (#{name})", steps: { one: "Primeiro passo", two: "Segundo passo", three: "Terceiro passo" } }
end }
