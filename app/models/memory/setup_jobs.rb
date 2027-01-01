# The applies of the Memória screen (P5-10a, spec/05 §7 "every apply on this screen is a live job"): starting the
# settings' apply and a slot's test, and the steps the kinds' runs ask. The owner's configure — the consent, the keys
# and the event — happens in his request (a pasted key is a secret and never rides a run's arguments); what these jobs
# apply is the runtime's side: the server recreated with the new settings, and the probe each slot really has
# (ADR-0027). The owner asks for them in person; an agent alone or an unattended run is refused by the kinds and by
# Autonomy::Policy before anything starts.
class Memory::SetupJobs
  # The kinds this screen starts, as Run stores them (P5-10b adds the banks' and the server's; P5-10g the update's; #406 the way
  # out of a server too old to start).
  KINDS = %w[ memory_apply memory_slot_test memory_sync memory_rebuild memory_repair memory_update memory_renew ].freeze

  class << self
    # The settings' apply: the server recreated with what the owner saved, then the verify sequence. Nothing applies
    # when memory is off — refused in words, where the notice says so — and one memory job at a time, as Saúde's fix
    # keeps.
    def apply
      if Memory.mode == "none"
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.nothing_to_apply"), field: "mode")
      end

      refuse_when_busy
      Run.start(:memory_apply)
    end

    # What he changed of memory while its extension was off, after that event: a key pasted alone waits for the server that holds the one
    # before it (#393). It goes there as the extension comes back, as the system, for the change was his and whoever turns it on only
    # lets it through. Refused while a memory job is at work, and the extension stays off: what waits is never left behind.
    # A choice this computer cannot run has nothing to apply: the job starts with the next one he makes (P5-12).
    def apply_missed(after:)
      if server_started? && Memory.mode != "none" && !Memory.elsewhere? && MemorySetup.current.unsupported.nil? && Event.where(action: "memory_setup_changed", id: after.succ..).exists?
        Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) { Run.start(:memory_apply, prov: "sistema") }
      end
    end

    # Whether turning these extensions on started that job, for the notice.
    def applying_missed?(turned_on)
      turned_on.include?(Memory.extension) && Run.at_work("memory_apply").present?
    end

    # Whether this Brain ever started its server here, by the runtime's own record: until then there is nothing to apply to.
    def server_started?
      Memory::Runtime.new.state.image.present?
    end

    # A slot's test. A slot the mode does not run has nothing to call, and is refused, not started.
    def start_slot_test(slot)
      setup = MemorySetup.current
      unless setup.runs?(slot)
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.not_running",
          the_slot: I18n.t(slot, scope: "memory_setup.slots_the")), field: "slot")
      end

      refuse_when_busy
      Run.start(:memory_slot_test, arguments: { "slot" => slot })
    end

    # The banks' sync asked now (P5-10b, spec/05 §7 "sincronizar agora"): the run the debounced asks would run, on a
    # card. Memory off has nothing to feed, refused in words; the sync itself stays bookkeeping — its rows record no
    # event, whatever voice asked.
    def sync_now
      if Memory.provider.nil?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.nothing_to_sync"), field: "mode")
      end

      refuse_when_busy
      Run.start(:memory_sync, arguments: Memory::Sync::Errand.arguments)
    end

    # The rebuild (P5-10b, spec/05 §2): the banks cleared and everything sent again, only what the owner confirmed in
    # the dialog — the digest the preview showed rides the run, and a corpus that changed since is refused in the
    # step, so the cost confirmed is the cost paid. Memory off is refused here, before the run exists.
    def rebuild(digest)
      if Memory.provider.nil?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.nothing_to_rebuild"), field: "mode")
      end

      refuse_when_busy
      Run.start(:memory_rebuild, arguments: { "digest" => digest, **Memory::Sync::Errand.arguments })
    end

    # The server's Reparar (P5-10b, spec/05 §1): what the runtime's own diagnose names, repaired, then the verify
    # sequence — never an install (a Reparar press never asks for the owner's password; the step says so).
    def repair
      refuse_when_busy
      Run.start(:memory_repair)
    end

    # The server's Atualizar (P5-10g, spec/05 §1): the update's job, started only where there is one (`available!`),
    # by the way its server allows (`way_to_update`), one memory job at a time. The renewal keeps the LLM its plan showed him, if any:
    # what he says yes to is that one's reading. The command's gate (P5-10h) asks both
    # before its own transaction — no call leaves the machine inside one (Outbound) — and names the way it found.
    def update(way: nil)
      available!
      way ||= way_to_update
      # A memory that starts again from nothing is what refazer does, a switch of its own for an agent with his words (D-14).
      Autonomy::Policy.authorize_carried("memory.rebuild") if way == :renewal
      refuse_when_busy
      way == :renewal ? Run.start(:memory_renew, arguments: { "agreed" => Memory::Agreement.terms }.compact) : Run.start(:memory_update)
    end

    # The update, with a server that answers; the renewal, with one too old to start (#406). One that does not answer and nobody tried to
    # start is refused in words: Reparar comes first, and what it finds decides.
    def way_to_update
      reach!
      :update
    rescue Brain::Error::Validation
      Memory::Renewal.due? ? :renewal : raise
    end

    # Whether there is an update to make, refused in words when there is none: the owner present, memory on and able to run here, a server
    # this Brain started, and an image that is not the one this Brain pins. The image is compared with the file's pin,
    # never with `current_image`: the server stays on the image it runs until Atualizar brings the pin. Asks the machine and the server nothing, so a queued job performs nothing on a test's machine and a
    # gate may ask it inside its transaction.
    def available!
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "memory_updated")
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("memory.update.owner_required")
      elsif Memory.provider.nil?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.nothing_to_update"), field: "mode")
      elsif (problem = Memory::OtherServer.not_here || MemorySetup.current.unsupported)
        raise Brain::Error::Validation.new(problem, field: "mode")
      elsif (image = Memory::Runtime.new.state.image).blank?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.server_never_started"), field: "server")
      elsif Memory::Runtime.new.unfinished?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.renewal_unfinished"), field: "server")
      elsif image == Memory::Runtime::Compose::PINNED_IMAGE
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.already_pinned", version: pinned_version), field: "server")
      else
        true
      end
    end

    # The server answers health, and is the one written down: another that answers in its place has no copy of his memory to give
    # (#406), and is told by its name. Refused in words otherwise (Saúde conserta first). It asks the server and Docker, so it never runs inside a transaction
    # (`Memory::SetupJobs.update` outside one; the gate, before its own).
    def reach!
      runtime = Memory::Runtime.new
      runtime.check("health")
      stray = runtime.stray
      raise Brain::Error::Validation.new(I18n.t(stray, scope: "memory.runtime.problems"), field: "server") if stray

      true
    rescue Run::Failure
      raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.server_down"), field: "server")
    end

    # One memory job at a time (spec/05 §7, ADR-0020 item 3), refused in words where the owner acted. Public for the
    # update's gate (P5-10h), which asks it before its dialog: a second press while a job runs is refused at once, not
    # after the owner read a plan and accepted it.
    def refuse_when_busy
      if (words = busy)
        raise Brain::Error::Validation.new(words, field: "slot")
      end
    end

    # What keeps another from going to work now, in words, or nil. One he canceled already is only awaited: he has nothing
    # left to cancel.
    def busy(but: nil)
      if (run = Memory::Runtime::Kinds.at_work(but:))
        I18n.t(run.canceled? ? "ending" : "busy", scope: "configurations.memory_setup_jobs")
      end
    end

    # The local decider's stop, as the system (P5-10c, ADR-0028): the owner's act that turned it off or picked
    # another decider persisted first (MemorySetup::Configurable), then this job stops the server that is Brain's
    # own and nothing else. One memory/decider job at a time (ADR-0020 item 3): one under way leaves the
    # still-running server for Saúde, whose memory check offers the stop — and says so here, where the owner
    # acted. The way back is starting the decider again, in the run's own words.
    def stop_decider
      if Memory::Runtime::Kinds.running?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.decider_stop_busy"), field: "decider")
      end

      Run.start(:decider_stop, prov: "sistema")
    end

    # The run's first step: the server answers. The decider does not go through it, and the step says so skipped.
    def reach_server(run)
      if run.arguments["slot"] == "decider"
        raise Run::Skipped, I18n.t("runs.kinds.memory_slot_test.skips.server")
      end

      Memory::Runtime.new.check("health")
      I18n.t("runs.kinds.memory_slot_test.results.server")
    end

    # The probe of the slot (Q-45's default): the verify check that exercises it — the store's extraction for the LLM,
    # the store and recall for the vectors and the reranker — and, for the decider, one judgement on the two demo
    # tasks. The probe document is forgotten again; the checks raise Run::Failure with the cause the owner reads.
    def probe(run)
      runtime = Memory::Runtime.new

      case run.arguments["slot"]
      when "decider"
        Memory::Decider.new.check
        I18n.t("runs.kinds.memory_slot_test.results.decider")
      when "llm"
        # A bank that keeps its texts whole calls no LLM as it stores: the test would pass on a key nobody tried.
        raise Run::Skipped, I18n.t("runs.kinds.memory_slot_test.skips.llm") unless Memory::Reading.new.current == Memory::Reading::BY_LLM

        runtime.check("store")
        runtime.check("forget")
        I18n.t("runs.kinds.memory_slot_test.results.llm")
      else
        runtime.check("store")
        runtime.check("recall")
        runtime.check("forget")
        I18n.t("runs.kinds.memory_slot_test.results.bank")
      end
    end

    # The words a sync's or a rebuild's step answers with (P5-10b): the report's numbers, in the screen's terms.
    # Nothing to do says so, and so do documents held, and a job that he stopped.
    def sync_report(report, kind: "memory_sync")
      if report.stopped
        I18n.t("runs.kinds.memory_sync.results.#{report.stopped}", count: report.sent)
      elsif report.held
        I18n.t(!Memory.elsewhere? && Memory::Runtime.new.unfinished? ? "unfinished" : "held", scope: "runs.kinds.memory_sync.results", count: report.pending)
      elsif report.sent.zero? && report.confirmed.zero? && report.forgotten.zero?
        I18n.t("runs.kinds.#{kind}.results.nothing", pending: report.pending)
      else
        I18n.t("runs.kinds.#{kind}.results.done", sent: report.sent, confirmed: report.confirmed,
          forgotten: report.forgotten, pending: report.pending)
      end
    end

    # The repair the runtime's own diagnose names (P5-10b): the repair run, or a skip that says why — nothing to
    # fix, or something not installed, by its name, which a Reparar press does not install (it may ask the owner's
    # password; installing the memory is its own act, with its own job, which Saúde offers). One mended may uncover another, as LM Studio off hides a server
    # that has to be created again: each is mended once, in the same press.
    def repair_diagnosed
      runtime, done = Memory::Runtime.new, []

      while (repair = (found = runtime.diagnose(decider: false)).repair) && repair != "install" && done.exclude?(repair)
        runtime.repair(repair)
        done << repair
      end

      if done.any?
        I18n.t("runs.kinds.memory_repair.results.done", repair: done.map { I18n.t(it, scope: "runs.kinds.memory_repair.repairs") }.to_sentence)
      else
        raise Run::Skipped, I18n.t(repair ? found.problem : "nothing", scope: "runs.kinds.memory_repair.skips")
      end
    end

    # The runs of this screen, newest last, for the page's cards: the ones under way, and the last one that ended, so
    # its error or result stays visible beside what acts.
    def visible
      recent = Run.where(kind: KINDS).order(id: :desc).limit(5).to_a
      live = recent.select { !it.finished? }
      ended = recent.find(&:finished?)
      (live + [ ended ].compact).sort_by(&:id).uniq
    end

    private
      # The server's own version when it answers, else the pin's short digest.
      def pinned_version
        Memory::Provider.of(Memory.provider).version.presence || Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE)
      rescue Brain::Extensions::MemoryProvider::Unavailable
        Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE)
      end
  end
end
