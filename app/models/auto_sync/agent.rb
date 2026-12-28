# The agent step of a round (spec/07 §5 step 3; F-08, L-11; the P0-06 matrix): the first connected agent Brain can restrict
# runs the prompt `update`, with the round's own `unattended` token (Harness::AgentStep, which says how it starts, what it
# leaves on record and how it fails). The round itself never answers a question the agent left. What the run read is the
# step's own report (AutoSync::Reading, spec/07 §5): a clean exit that pulled nothing from any enabled source fails the
# step, and Saúde repeats it in plain words. The read tools of his connectors (AutoSync::Connectors) are worked out here, as
# the step starts, so what he turned off while the round waited is out of it. With no agent available every other step
# runs (G-06).
module AutoSync::Agent
  class << self
    def run(run)
      connectors = AutoSync::Connectors.tools_for(AutoSync.agent)
      run.record_connectors(connectors)
      Harness::AgentStep.new(run, scope: "auto_sync.agent").perform(AutoSync.prompt(run, reading: connectors.any?), connectors:) { judge_reading(run) }
    end

    private
      # What the step says of the run's own reads (spec/07 §5, Brain 2 2.66.2), once the agent exited cleanly and left
      # no question: a complete read is the ✓ of before; a partial one passes naming what it missed; a run that pulled
      # nothing from any enabled source fails, in the words Saúde repeats; and with nothing to read — Fontes empty, or
      # only the kinds that leave no trace when nothing changed — it says so, and passes.
      def judge_reading(run)
        reading = AutoSync::Reading.of(run)
        run.record_reading(pulled: reading.pulled, missed: reading.missed)

        if reading.complete?
          I18n.t("auto_sync.agent.done")
        elsif reading.anything? && reading.pulled.any?
          I18n.t("auto_sync.agent.done_partial", sources: reading.missed.to_sentence)
        elsif reading.anything?
          raise Run::Failure, I18n.t("runs.kinds.auto_sync.failures.silent", sources: reading.missed.to_sentence)
        else
          I18n.t("auto_sync.agent.done_no_sources")
        end
      end
  end
end
