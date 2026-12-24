# The applies of the Memória screen (P5-10a, spec/05 §7 "every apply on this screen is a live job"): starting the
# settings' apply and a slot's test, and the steps the kinds' runs ask. The owner's configure — the consent, the keys
# and the event — happens in his request (a pasted key is a secret and never rides a run's arguments); what these jobs
# apply is the runtime's side: the server recreated with the new settings, and the probe each slot really has
# (ADR-0027). The owner asks for them in person; an agent alone or an unattended run is refused by the kinds and by
# Autonomy::Policy before anything starts.
class Memory::SetupJobs
  # The kinds this screen starts, as Run stores them (P5-10b adds the banks' and the server's).
  KINDS = %w[ memory_apply memory_slot_test memory_sync memory_rebuild memory_repair ].freeze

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

    # A slot's test. A slot the mode does not run has nothing to call, and is refused, not started.
    def start_slot_test(slot)
      setup = MemorySetup.current
      unless setup.runs?(slot)
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.not_running",
          slot: I18n.t(slot, scope: "memory_setup.slots")), field: "slot")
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
      Run.start(:memory_sync)
    end

    # The rebuild (P5-10b, spec/05 §2): the banks cleared and everything sent again, only what the owner confirmed in
    # the dialog — the digest the preview showed rides the run, and a corpus that changed since is refused in the
    # step, so the cost confirmed is the cost paid. Memory off is refused here, before the run exists.
    def rebuild(digest)
      if Memory.provider.nil?
        raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.nothing_to_rebuild"), field: "mode")
      end

      refuse_when_busy
      Run.start(:memory_rebuild, arguments: { "digest" => digest })
    end

    # The server's Reparar (P5-10b, spec/05 §1): what the runtime's own diagnose names, repaired, then the verify
    # sequence — never an install (a Reparar press never asks for the owner's password; the step says so).
    def repair
      refuse_when_busy
      Run.start(:memory_repair)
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
    # Nothing to do says so.
    def sync_report(report, kind: "memory_sync")
      if report.sent.zero? && report.confirmed.zero? && report.forgotten.zero?
        I18n.t("runs.kinds.#{kind}.results.nothing", pending: report.pending)
      else
        I18n.t("runs.kinds.#{kind}.results.done", sent: report.sent, confirmed: report.confirmed,
          forgotten: report.forgotten, pending: report.pending)
      end
    end

    # The repair the runtime's own diagnose names (P5-10b): the repair run, or a skip that says why — nothing to
    # fix, or a runtime that was never installed, which a Reparar press does not install (it may ask the owner's
    # password; installing the memory is its own act, with its own job).
    def repair_diagnosed
      runtime = Memory::Runtime.new
      repair = runtime.diagnose.repair

      if repair.blank?
        raise Run::Skipped, I18n.t("runs.kinds.memory_repair.skips.nothing")
      elsif repair == "install"
        raise Run::Skipped, I18n.t("runs.kinds.memory_repair.skips.install")
      end

      runtime.repair(repair)
      I18n.t("runs.kinds.memory_repair.results.done", repair: I18n.t(repair, scope: "runs.kinds.memory_repair.repairs"))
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
      def refuse_when_busy
        if Memory::Runtime::Kinds.running?
          raise Brain::Error::Validation.new(I18n.t("configurations.memory_setup_jobs.busy"), field: "slot")
        end
      end
  end
end
