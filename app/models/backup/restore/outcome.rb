# What the last restore came to, told once in Atividade by the Brain that runs now (as Update::Outcome tells an update's): the
# program that switches runs without Rails, and an event of the Brain that left is in that Brain. It runs at the first start
# after the switch, every five minutes (Backup::Schedule.tick), and before another copy or restore starts, always under the
# backup's lock, so never twice at once.
#
# One that went live brings the copy's packages that are not here (Backup::Restore::Packages), and has three things to follow it. The search index came with its rows, whole or not (issue #112), and **is
# written again** (Search.rebuild). The other two are the memory server's, which was not switched with the databases:
#
# - **the account of what that server holds** (Memory::Document) is taken from the Brain that was there. The copy's own says
#   what it held on the copy's day: with it, a document handed since would never be forgotten;
# - **the sync is asked for**, as a write asks for it (Memory::Sync.request_later), so the server does not go on answering with
#   what this Brain has not. Never while memory is off in either Brain, nor to anywhere the one that was there did not send.
module Backup::Restore::Outcome
  VERBS = { "succeeded" => "restore_applied", "rolled_back" => "restore_rolled_back", "failed" => "restore_failed" }.freeze

  class << self
    def settle(job = Backup::Restore.job)
      Backup::Restore::LettingGo.settle
      return unless job.read

      # One whose program died is closed here when it never went live, or when what it put in place serves and is sound.
      reconciliation = Brain::Updater::Restore::Reconciliation.new(data_dir: Backup::Restore.data_dir, app_dir: Update.app_dir || job.path.dirname)
      reconciliation.close_untouched
      reconciliation.complete_forward(version: Update.installed_version, healthy: -> { Update.sound? })

      state = job.read
      if state["settled"]
        job.update { it["memory"] = "in_step" } if asked_at(state) && !memory_pending?(state)
      elsif (verb = VERBS[state["status"]])
        applied = state["status"] == "succeeded"
        if applied
          Backup::Restore::Closing.settle(state)
          begin_on_these_databases(state)
          Backup::Restore::Beside.follow(state)
          packages = Backup::Restore::Packages.place(state)
        end
        account = the_servers_account(state) if applied
        tell_once(verb, state, **packages.to_h) { account&.call }
        asked = applied && ask_for_a_sync(state)
        Search::RebuildJob.perform_later if applied
        job.update { |ended| ended.merge!("settled" => true, "memory" => asked || nil, "packages" => packages.to_h[:packages]) }
        Backup::Restore::Packages.discard(state["id"])
        Run.requeue_waiting
        # Those the switch left out of the start come back, in whichever Brain it is.
        Extension::NativesJob.perform_later if Extension::Natives.state.restore
      end
      sweep unless job.read["status"] == "running"
      job.read
    end

    # The sync is one job, which may die with its worker, and nobody may write for days: the five-minute look asks for it again
    # until the server is in step (Backup::Schedule.tick). And while it has another Brain's documents, whenever memory was turned on.
    def ask_again(job = Backup::Restore.job)
      Memory::Sync.request_later if (state = job.read) && state["settled"] && (memory_pending?(state) || Memory.of_another?)
    end

    # Whether the memory server may still hold what this Brain has not: the sync was asked for and none has ended since with
    # nothing left to do. Turning memory off ends it too.
    def memory_pending?(state)
      asked = asked_at(state) and Memory.provider.present? && !Memory::Sync.in_step_since?(asked)
    end

    private
      # At every look, as what makes a new data folder may write in it for a moment after its Brain was killed (FromImport.watch).
      def sweep = Brain::Updater::Restore::Leftovers.new(Backup::Restore.directory).sweep

      # For one that had no start of its own to do it at (Backup::Restore.arrive): only what nobody touched since the switch.
      # And the folder a way back took its files from is let go, if its program died before it could.
      def begin_on_these_databases(state)
        Run.close_restored(untouched_since: Backup::Restore.left_at(state))
        Brain::Updater::Restore::Swap.for(state, data_dir: Backup::Restore.data_dir, app_dir: Update.app_dir || Backup::Restore.directory).retire!
      rescue SystemCallError, Brain::Updater::Swap::Unresolvable => error
        Rails.error.report(error, handled: true)
      end

      # The event says which restore it tells, so one cut before the job was closed is not told twice.
      def tell_once(verb, state, **more)
        ApplicationRecord.transaction do
          next if Event.where(action: VERBS.values).exists?([ "json_extract(particulars, '$.restore') = ?", state["id"] ])

          yield
          tell verb, state, **more
        end
      end

      def asked_at(state)
        Time.iso8601(state["memory"].to_s)
      rescue ArgumentError
        nil
      end

      def tell(verb, state, **more)
        Event.create! action: verb, eventable_type: Backup::Restore.name, prov: "sistema", source: "painel", occurred_on: Current.today,
          presence: "system", actor_kind: "system",
          particulars: { restore: state["id"], at: state.dig("plan", "at"), safety: state.dig("plan", "safety"), reason: state["reason"], rollback: state["rollback"],
                         start_failed: (true if state["start_failed"]), newer: (state.dig("plan", "newer").presence if state["status"] == "succeeded"),
                         import: (true if state.dig("plan", "import")), **more }.compact
      end

      # What writes it here, read and judged before anything is held (every text of his is read again). His yes to the LLM goes along while it
      # covers what this Brain has (Memory::Agreement.covering). Without the account, nobody knows whose the server's documents are: Brain
      # asks it nothing until he rebuilds the memory, and says so.
      def the_servers_account(state)
        kept = Backup::Restore.directory.join("kept-#{state["id"]}", "storage", Backup::Restore::Preparation.primary)
        rows = Backup::Source.open(kept) { |was| was.prepare("SELECT * FROM memory_documents ORDER BY id") { it.execute.each_hash.to_a } }
        rows, another = rows.map { it.slice(*Memory::Document.column_names).except("id") }, another_brain?(kept)
        rows = Memory::Agreement.covering(rows) unless another
        -> { Memory::Document.take_over(rows, another:) }
      rescue SQLite3::Exception, SystemCallError => error
        Rails.error.report(error, handled: true)
        -> { Memory::Document.lose_track }
      end

      # Two Brains with no event in common: one imported and the one before it. The same code is another record in each.
      def another_brain?(kept) = Backup::Restore::Side.at(kept) { Backup::Restore::Side.live.parted_from(it).zero? }

      # Answers when it was asked for, or nil.
      def ask_for_a_sync(state)
        was, now = state.dig("plan", "memory"), Memory.reach
        return if was.nil? || now.nil? || (now - was).any?

        Time.current.utc.iso8601(3).tap { Memory::Sync.request_later }
      end
  end
end
