# The agent step of a round (spec/07 §5 step 3; F-08, L-11; the P0-06 matrix): the round's own token, `unattended` (D-10),
# in a file only the owner reads inside the working folder, is what the agent's MCP config names; the first connected agent
# Brain can restrict runs the prompt `update` under Harness::Restriction, with no shell, no file tool and no bypass flag,
# from a folder of Brain's that goes once the run is over. What the session learned is recorded as P4-10 records a
# resume's: its session id on the run, each permission it was denied as a question for the owner, who answers in Revisão;
# the round itself never answers. The token is revoked with the step, however it ended.
#
# With no agent available (nothing connected, or nothing Brain can restrict) the step ends with a warning, "agente
# indisponível", and every other step runs (G-06). An agent that cannot be restricted is named in the warning, with its
# reason; a refusal on the way (the program gone, the harness disconnected) fails the step with the owner's words for it.
module AutoSync::Agent
  class << self
    def run(run)
      if (harness = AutoSync.agent).nil?
        raise Run::Warning, I18n.t("auto_sync.agent.unavailable", reason: unavailable_reason)
      end

      token = AccessToken.issue_run(name: I18n.t("auto_sync.agent.token_name", run: run.code), expires_at: AccessToken::RUN_LIFETIME.from_now)
      begin
        run.record_harness(harness)
        result = Harness::Session.run(harness, prompt: AutoSync.prompt(run), url: Harness.machine.base_url, token: token.token, run:)

        if result.ok
          run.record_session(result.session)
          if (questions = Question.record_denials(result.denials, run:)).any?
            raise Run::Ask, I18n.t("auto_sync.agent.asked", count: questions.size)
          end

          I18n.t("auto_sync.agent.done")
        else
          raise Run::Failure, I18n.t(result.timed_out ? "runs.kinds.auto_sync.failures.timed_out" : "runs.kinds.auto_sync.failures.exit", code: result.exit_code)
        end
      rescue Harness::Refused => refused
        raise Run::Failure, Harness::Kinds.message_for(refused)
      ensure
        token.revoke
      end
    end

    private
      # Why no agent can run: nothing connected, or the first connected one Brain cannot restrict, with its own reason.
      def unavailable_reason
        if (other = AutoSync.unrestrictable_agent)
          I18n.t("auto_sync.agent.unrestrictable", agent: other.name, reason: I18n.t("harnesses.refusals.cannot_restrict"))
        else
          I18n.t("auto_sync.agent.none_connected")
        end
      end
  end
end
