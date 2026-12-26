# The probe's live job (E-12, spec/06 §4, P6-01a): an owner act in person (Run::Kind) — the owner asks his agent
# about its own Google connector, from Conexões. One step: the restricted run (no tool allowed at all,
# Harness::Restriction::NO_TOOLS), the answer parsed and stored as data. The step is idempotent: a run interrupted
# takes up again and probes anew. A probe that finds no answer stores its `falhou` row — the reason Conexões shows —
# and fails the run in the owner's words, so Tentar de novo retries it. A refusal says why in Brain's words, never
# with what the agent printed (L-07).
#
# Defined when the app is prepared (config/initializers/connections.rb), so `Run.start` knows them before anything
# else loads this file.
module Connections::Kinds
  extend self

  def define
    Run.define :connection_probe, as: :owner_act, in_person: true, alone: "configurations.connection_probes.create.already_running" do
      step(:probe, idempotent: true) { |run| Connections::Kinds.probe(run) }
    end
  end

  # Starts a probe unless one of the connection is unfinished, or canceled with its agent still at work (E-12: while one
  # is, Sondar stands disabled and a second press is refused — the prototype's `iniciar` never starts a second job). The
  # check and the start share one transaction, and SQLite's write transactions begin IMMEDIATE (Rails 8.1's adapter), so
  # two presses in the same instant serialize and the second finds the first's run committed: the check-then-act of
  # P6-01a's controller is closed. Answers the run, or nil when a probe is already under way.
  def start_probe
    Run.transaction do
      unless Connections::Probe.probe_active? || Run.at_work("connection_probe")
        Run.start(:connection_probe, arguments: { connection: Connections::Probe::CONNECTION })
      end
    end
  end

  def probe(run)
    connection = run.arguments["connection"]
    # The one that can answer with no tool at all, whichever was connected first. The run keeps it, to say who answered.
    harness = Harness::AgentStep.agent(tools: Harness::Restriction::NO_TOOLS)
    raise Run::Failure, Harness::AgentStep.unavailable_reason(tools: Harness::Restriction::NO_TOOLS).upcase_first unless harness

    run.record_harness(harness)
    result = run_the_agent(harness, run)
    raise Run::Failure, timed_out_message(result) unless result.ok

    probe = Connections::Probe.read(result.text, connection:)
    probe.save!
    raise Run::Failure, probe.message unless probe.ok?
  rescue Harness::Refused => refused
    raise Run::Failure, Harness::Kinds.message_for(refused)
  end

  private

  def run_the_agent(harness, run)
    Harness::Session.run(harness, prompt: Connections::Probe.prompt, url: Harness.machine.base_url, run:, tools: Harness::Restriction::NO_TOOLS)
  end

  def timed_out_message(result)
    I18n.t(result.timed_out ? "connections.probe.failures.timed_out" : "connections.probe.failures.exit", code: result.exit_code)
  end
end
