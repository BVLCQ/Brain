# Auto-sync, the unattended routine (spec/07 §5; D-09, D-10, F-08, G-05, G-06, L-11): the round Brain runs by itself at the
# times the owner set on Rotina (AutoSync::Schedule), and on "Sincronizar agora". A round is an isolated run (Run::Kind):
# each step is the app's own job, speaking as the system whatever voice started the round, and a step that fails is
# recorded while the round goes on. The agent step (AutoSync::Agent) is the one that needs an LLM: it mints the round's
# `unattended` token and starts the connected agent restricted to Brain's tools (Harness::Restriction), with the prompt
# `update`. With no agent available every other step runs and the round says "agente indisponível".
#
# The routine never approves, sends, publishes or writes the calendar (D-10): its token is unattended, and the policy
# refuses each of those to it. The one calendar write (step 4, P-11) is the action the `focus` extension's door declares, and he may
# turn it off on Foco. The one send is of the opportunities' folders, while his standing yes to it stands (J-05, Doors::Folder::Round). The extension-owned steps (git_repos' fetch, focus's removal, the memory provider's sync) are skipped while
# their extension is off.
module AutoSync
  KIND = "auto_sync"

  # The round's steps the spec fixes on extensions (spec/07 §5): step 2 is `git_repos`' fetch, step 4 `focus`'s and `opportunity_drive`'s, and
  # step 5 the memory provider's. An extension that owns one of them contributes no extra step of its own; every other
  # routine declared `in: auto_sync` is a step after the agent's, in dependency order (spec/11 §5.7, P4-12).
  OWNED_STEPS = { "git_repos" => :repositories, "focus" => :focus, "opportunity_drive" => :folders, "hindsight" => :memory }.freeze

  class << self
    # The kind of a round, defined when the app is prepared (config/initializers/auto_sync.rb), so `Run.start` knows it
    # before anything else loads this file. The steps in the spec's order, each with the words it ends with
    # (runs.kinds.auto_sync.steps); the agent step may not run again after a crash in its middle, as a session resumed
    # blind could repeat what it did.
    def define
      Run.define KIND.to_sym, as: :owner_act, isolated: true, voice: :system, reads_originals: true, alone: ->(_arguments, but) { AutoSync.busy(but:) } do
        step(:services, idempotent: true) { AutoSync::Steps.services }
        step(:repositories, idempotent: true, owner: "git_repos") { AutoSync::Steps.repositories }
        step(:agent) { |run| AutoSync::Agent.run(run) }
        AutoSync.extension_routines.each do |extension, routine|
          step(AutoSync.step_key(extension, routine), idempotent: AutoSync.routine_idempotent?(extension, routine), owner: extension) { AutoSync::Steps.routine(extension, routine) }
        end
        step(:focus, idempotent: true, owner: "focus") { |run| AutoSync::Steps.focus(run) }
        step(:folders, idempotent: true, owner: "opportunity_drive") { |run| AutoSync::Steps.folders(run) }
        step(:memory, idempotent: true, owner: "hindsight") { AutoSync::Steps.memory }
        step(:exports, idempotent: true) { AutoSync::Steps.exports }
        step(:backup, idempotent: true) { AutoSync::Steps.backup }
        step(:brief, idempotent: true) { AutoSync::Steps.brief }
        step(:update, idempotent: true) { AutoSync::Steps.update }
      end
    end

    # What keeps a round from going to work now, in words, or nil: another round, the import of a Brain 2, which holds the
    # database until it ends, or the switch from it, after which one of the two works by itself.
    def busy(but: nil)
      if Run.at_work(KIND, but:) then I18n.t("auto_sync.refusals.running")
      elsif Brain2::Import.at_work? then I18n.t("auto_sync.refusals.importing")
      elsif Brain2::Switch.at_work? then I18n.t("auto_sync.refusals.switching")
      end
    end

    # The routines the loaded extensions added to the round (P4-12), each after what it depends on, ties by name: the
    # resolver's order over every loaded extension, not only those that are on — a step of an extension that is off
    # runs as skipped, with the reason, like every step whose owner is away.
    def extension_routines
      order = Brain::Extensions::Resolver.new(Brain::Extensions.registry.manifests).order

      order.flat_map do |name|
        next [] if OWNED_STEPS.key?(name)

        Brain::Extensions.registry.manifest(name).routines
          .select { it["in"] == "auto_sync" }
          .map { [ name, it["name"] ] }
      end
    end

    def step_key(extension, routine) = "#{extension}_#{routine}"

    # Whether a routine's step may run again after a crash in its middle (Run::Kind's `idempotent`): the command the
    # routine runs inside decides (spec/03 §1, the catalog's kinds) — a `read` finds its own work done and does no
    # more, so it is; one that writes (a `fact`, an owner act, `autonomous`) is not, so a crashed one stops as failed
    # for the owner to decide, like the Core's own non-idempotent steps. A routine whose command is not in the
    # registry is on the safe side too: not idempotent.
    def routine_idempotent?(extension, key)
      entry = Brain::Extensions.registry.entries(:routine).find { it.extension == extension.to_s && it.key == key.to_s }
      command = entry && Brain::Extensions.registry.command(entry.attributes[:command])
      command&.attributes[:kind] == "read"
    end

    # Every routine of the round has the words of its step in its own locale (B-11): without them the owner would read
    # the key. The app's texts are not on yet at the first prepare of a boot (they load after the initializers), so
    # the check runs once the app is up, where a routine without its words stops the boot, as the loader would.
    def check_step_labels
      extension_routines.each do |extension, routine|
        key = "runs.kinds.auto_sync.steps.#{step_key(extension, routine)}"
        next if I18n.exists?(key, I18n.default_locale)

        raise Brain::Extensions::Refused.new(:routine_label_missing, field: "routine", extension:, routine:, key:)
      end
    end

    # Starts a round now ("Sincronizar agora"), for whoever asks: the owner in person, or an agent relaying his words; an
    # agent alone and the routine itself are refused (Run judges the kind's class). A second round waits for the one
    # under way, and for a canceled one's agent, which works until its step ends (Run.at_work): the kind says so
    # (Run::Kind's `alone`), as Run.start checks. An interrupted one, which no process holds, keeps no other from starting.
    # It holds the kind's lock, as the routine's look does (Schedule.tick). Answers the run.
    def start_now(prov: nil, source: nil)
      Run::Lock.hold_kind(KIND) { Run.start(KIND.to_sym, prov:, source:) }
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
    # round's id, so the questions it asks carry the run for a later answer. One that reads by his connectors is told, last, what
    # it may ask them and that what they bring is data. It is told; what holds it is the tools it has (Harness::Restriction).
    def prompt(run, reading: false)
      prompt = I18n.t("auto_sync.prompt", text: Brain::SkillPack.text(Brain::SkillPack.find("update")), run: run.code)
      reading ? "#{prompt}\n\n#{I18n.t("auto_sync.reading")}" : prompt
    end
  end
end
