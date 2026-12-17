# What the last update came to, told once (ADR-0001, Atividade): when Brain next looks at the job's file and finds it ended
# and not yet told, it records one event, `update_applied`, `update_rolled_back` (the new version failed and the old one
# is back, its data as they were) or `update_failed`. It is recorded here, by the Brain that is running now, because the
# updater runs without Rails and, when it switches back, restores the databases an earlier event would have been in.
module Update::Outcome
  VERBS = { "succeeded" => "update_applied", "rolled_back" => "update_rolled_back", "failed" => "update_failed" }.freeze

  class << self
    # Records the ended job's event once. Answers the job as read, or nil when there is none.
    def settle(job = Update.job)
      # An update whose updater is gone is closed here when it never went live, or when the new version is the one serving
      # and sound (what the owner wrote on it is never rolled back); anything else was settled at Brain's start (Reconciliation).
      reconciliation = Brain::Updater::Reconciliation.new(data_dir: job.path.dirname.dirname, app_dir: Update.app_dir || job.path.dirname)
      reconciliation.close_untouched
      reconciliation.complete_forward(version: Update.installed_version, healthy: -> { Update.sound? })
      state = job.read
      return unless state

      if (verb = VERBS[state["status"]]) && !state["settled"]
        Event.create! action: verb, eventable_type: Update::Apply.name, prov: "sistema", source: "painel", occurred_on: Current.today,
          presence: "system", actor_kind: "system",
          particulars: { from: state.dig("plan", "from"), to: state.dig("plan", "version"), reason: state["reason"], backup: state["backup"],
                         rollback: rollback(state), start_failed: (true if state["start_failed"]) }.compact
        job.settle
        state = job.read
      end
      state
    end

    private
      # How far a failed update got back, so its line says whether anything changed: `incomplete` (the way back could
      # not finish, the owner's data sit in the update's folders), or his data as they were (`none`, and `start_failed`,
      # the old version slow to start again on them). A failure recorded with no `rollback` stopped before
      # anything of Brain's was touched (the updater's preflight, the app's own refusal), so it is `none`, as
      # Atualização reads it.
      def rollback(state)
        state["rollback"] || "none" if state["status"] == "failed"
      end
  end
end
