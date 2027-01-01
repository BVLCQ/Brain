# The Core's steps of a round (spec/07 §5, steps 1, 2 and 4–9): each the app's own job, speaking as the system (Run::Kind
# `voice: :system`), each ending with its result in words, or skipped, with the reason, while its owner is off. A
# step that raises fails in the journal and the round goes on (Run::Kind `isolated:`). The agent step is its own (AutoSync::Agent).
module AutoSync::Steps
  REPOSITORIES = "git_repos"
  FOCUS = "focus"
  FOLDERS = "opportunity_drive"

  class << self
    # 1. Serviços: Brain's watch over the services the extensions need (Services::Watch), which repairs what is safe alone
    #    and leaves the rest for Saúde. Never installs anything unattended (B-04).
    def services
      Services::Watch.run
      watch = Memory::Runtime.new.state.watch

      if watch["off"]
        I18n.t("auto_sync.steps.services.off")
      elsif Memory.elsewhere?
        Memory::OtherServer::Standing.new.to_s || I18n.t("auto_sync.steps.services.ok")
      elsif watch["problem"].blank?
        I18n.t("auto_sync.steps.services.ok")
      elsif watch["run"].present?
        I18n.t("auto_sync.steps.services.repair", problem: I18n.t(watch["problem"], scope: "memory.runtime.problems", default: ""))
      else
        I18n.t("auto_sync.steps.services.left", problem: I18n.t(watch["problem"], scope: "memory.runtime.problems", default: ""))
      end
    end

    # 2. Repositórios: the `git_repos` extension's fetch, run as that extension; skipped while it is off.
    def repositories
      unless Brain::Extensions.on?(REPOSITORIES)
        raise Run::Skipped, I18n.t("auto_sync.steps.repositories.off", extension: Brain::Extensions.registry.manifest(REPOSITORIES)&.title || REPOSITORIES)
      end

      readings = Brain::Extensions.routine(REPOSITORIES, :fetch).fetch("repositories")
      counts = readings.map { it["outcome"] }.tally
      I18n.t(readings.empty? ? "sources.repository_fetches.summary.none" : "sources.repository_fetches.summary.done",
        count: readings.size, news: counts.fetch("novidades", 0), quiet: counts.fetch("sem_novidade", 0), failed: counts.fetch("falhou", 0))
    end

    # 3. The extension routines the loaded extensions added to the round (P4-12, spec/07 §5): each after the agent's,
    #    in dependency order, run as its extension inside the command it names (R5); skipped while its extension is
    #    off, with the words for it.
    def routine(extension, key)
      title = Brain::Extensions.registry.manifest(extension)&.title || extension
      title = "“#{title}”" if Brain::Extensions.registry.packages.key?(extension)
      raise Run::Skipped, I18n.t("auto_sync.steps.routine.off", extension: title) unless Brain::Extensions.on?(extension)

      answer = Brain::Extensions.routine(extension, key)
      if answer.is_a?(Hash) && answer["total"].is_a?(Integer)
        I18n.t("auto_sync.steps.routine.counted", extension: title, count: answer["total"])
      else
        I18n.t("auto_sync.steps.routine.done", extension: title)
      end
    end

    # 4. Foco: the `focus` extension's one calendar write (P-11, Doors::Calendar::Removal), which takes the blocks still ahead of closed
    #    tasks out. It speaks as what it is, a run with nobody present, and not as the system: the policy lets that voice do this alone.
    def focus(run)
      unless Brain::Extensions.on?(FOCUS)
        raise Run::Skipped, I18n.t("auto_sync.steps.focus.off", extension: Brain::Extensions.registry.manifest(FOCUS)&.title || FOCUS)
      end

      Current.set(presence: "unattended", actor_kind: nil, run:) { Brain::Extensions.routine(FOCUS, :remove_closed) }
    end

    # 4, too. Pastas no Drive: the opportunities' folders that are missing, under the owner's standing yes (J-05, Doors::Folder::Round), with
    #    nobody present, as Foco's.
    def folders(run)
      unless Brain::Extensions.on?(FOLDERS)
        raise Run::Skipped, I18n.t("auto_sync.steps.folders.off", extension: Brain::Extensions.registry.manifest(FOLDERS)&.title || FOLDERS)
      end

      Current.set(presence: "unattended", actor_kind: nil, run:) { Brain::Extensions.routine(FOLDERS, :sync) }
    end

    # 5. Memória: the sync of the banks (Memory::Sync) when a provider is set; skipped with memory off.
    def memory
      raise Run::Skipped, I18n.t("auto_sync.steps.memory.off") unless Memory.provider

      report = Memory::Sync.new.run
      return Memory::SetupJobs.sync_report(report) if report.held || report.stopped

      I18n.t("auto_sync.steps.memory.done", sent: report.sent, confirmed: report.confirmed, forgotten: report.forgotten, pending: report.pending)
    end

    # 6. Exportações (C-09): the goals' exports on this computer, written again when their goal changed (Export::Refresh).
    def exports
      Export::Refresh.run.message || raise(Run::Skipped, I18n.t("auto_sync.steps.exports.none"))
    end

    # 7. Backup (C-11): the weekly copy's own look, asked now (Backup::Schedule): it starts the copy's job when the owner's
    #    hour passed with none made, and otherwise says when the next one comes.
    def backup
      raise Run::Skipped, I18n.t(Backup.door_setting&.consent_void? ? "waiting" : "off", scope: "auto_sync.steps.backup") unless Backup.weekly?

      if Backup::Schedule.tick
        I18n.t("auto_sync.steps.backup.started")
      elsif Run.at_work(Backup::KIND)
        I18n.t("auto_sync.steps.backup.running")
      else
        raise Run::Skipped, I18n.t("auto_sync.steps.backup.not_due", at: I18n.l(Backup::Schedule.new.next_slot(Current.time), format: "%d/%m %H:%M"))
      end
    end

    # 8. Brief: a quiet one when the agent wrote none today.
    def brief
      if Narrative.latest("brief")&.written_on == Current.today
        I18n.t("auto_sync.steps.brief.exists")
      else
        Narrative.write(kind: "brief", body: I18n.t("auto_sync.steps.brief.body"))
        I18n.t("auto_sync.steps.brief.written")
      end
    end

    # 9. Atualização: the check only (Update::Check); applying is the owner's, from the app icon (B-03). And the catalog's list of
    #    removed extensions (N-04, Extension::Catalog), whose own schedule may have read it today already.
    def update
      found = Update::Check.run
      state = Update.state.read
      removed = Extension::Catalog.tick

      said = if state["error"].present?
        I18n.t("auto_sync.steps.update.failed")
      elsif found
        I18n.t("auto_sync.steps.update.available", version: found["version"])
      else
        I18n.t("auto_sync.steps.update.current")
      end
      removed.any? ? "#{said} #{I18n.t("auto_sync.steps.update.removed", names: removed.to_sentence, count: removed.size)}" : said
    end
  end
end
