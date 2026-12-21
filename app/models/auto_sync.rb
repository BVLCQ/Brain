# Auto-sync, the unattended routine (spec/07 §5; D-09, D-10, F-08, G-05, G-06, L-11): the round Brain runs by itself at the
# times the owner set on Rotina (AutoSync::Schedule), and on "Sincronizar agora". A round is an isolated run (Run::Kind):
# each step is the app's own job, speaking as the system whatever voice started the round, and a step that fails is
# recorded while the round goes on. The agent step (AutoSync::Agent) is the one that needs an LLM: it mints the round's
# `unattended` token and starts the connected agent restricted to Brain's tools (Harness::Restriction), with the prompt
# `update`. With no agent available every other step runs and the round says "agente indisponível".
#
# The routine never approves, sends, publishes or writes the calendar (D-10): its token is unattended, and the policy
# refuses each of those to it; the one calendar write (step 4, P-11) comes with the `focus` extension. Steps whose owner is
# not built yet (focus, exports, backup) are skipped and say so; the extension-owned ones (git_repos' fetch, the memory
# provider's sync) are skipped while their extension is off.
module AutoSync
  KIND = "auto_sync"

  class << self
    # The kind of a round, defined when the app is prepared (config/initializers/auto_sync.rb), so `Run.start` knows it
    # before anything else loads this file. The steps in the spec's order, each with the words it ends with
    # (runs.kinds.auto_sync.steps); the agent step may not run again after a crash in its middle, as a session resumed
    # blind could repeat what it did.
    def define
      Run.define KIND.to_sym, as: :owner_act, isolated: true, voice: :system do
        step(:services, idempotent: true) { AutoSync::Steps.services }
        step(:repositories, idempotent: true, owner: "git_repos") { AutoSync::Steps.repositories }
        step(:agent) { |run| AutoSync::Agent.run(run) }
        step(:focus, idempotent: true, owner: "focus") { AutoSync::Steps.focus }
        step(:memory, idempotent: true, owner: "hindsight") { AutoSync::Steps.memory }
        step(:exports, idempotent: true) { AutoSync::Steps.exports }
        step(:backup, idempotent: true) { AutoSync::Steps.backup }
        step(:brief, idempotent: true) { AutoSync::Steps.brief }
        step(:update, idempotent: true) { AutoSync::Steps.update }
      end
    end

    # Starts a round now ("Sincronizar agora"), for whoever asks: the owner in person, or an agent relaying his words; an
    # agent alone and the routine itself are refused (Run judges the kind's class). A second round waits for the one
    # under way. The check and the start hold the kind's lock together (Run::Lock.hold_kind), so a tick racing this
    # cannot both pass it: the second starter finds the first one's round, and loses. Answers the run.
    def start_now(prov: nil, source: nil)
      Run::Lock.hold_kind(KIND) do
        if active_round
          raise Brain::Error::Validation.new(I18n.t("auto_sync.refusals.running"), field: "run")
        else
          Run.start(KIND.to_sym, prov:, source:)
        end
      end
    end

    # The round under way (queued, or running with a process holding it), or nil. An interrupted one, which no process
    # holds, is the owner's to take up or cancel on its page, and keeps no other round from starting.
    def active_round
      Run.where(kind: KIND, status: Run::STATUSES.values_at(:queued, :running)).order(id: :desc).to_a.find { !it.interrupted? }
    end

    # The last round, with its steps, whatever its state: the one Rotina's card follows.
    def last_round
      Run.includes(:steps).where(kind: KIND).order(id: :desc).first
    end

    # The agent a round runs: the first connected harness Brain can restrict (F-08, L-11), or nil with none.
    def agent
      Harness.order(:id).to_a.select(&:connected?).find { it.agent.restrictable? }
    end

    # A connected agent Brain cannot restrict (Codex, Cursor), for the warning's reason; nil with none connected.
    def unrestrictable_agent
      Harness.order(:id).to_a.find { it.connected? && !it.agent.restrictable? }
    end

    # What the agent is told in a round: the prompt `update` (Brain::SkillPack, as the MCP server serves it), then the
    # round's id, so the questions it asks carry the run for a later answer.
    def prompt(run)
      I18n.t("auto_sync.prompt", text: Brain::SkillPack.text(Brain::SkillPack.find("update")), run: run.code)
    end
  end
end
