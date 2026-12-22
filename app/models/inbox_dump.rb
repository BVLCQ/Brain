# "Pedir ao agente agora" (P4-11b, spec/07 §2 with §5's limits; the owner's pick B of `documentos` and C of `leitor`):
# the owner asks the connected agent to process the inbox now, instead of waiting for the next Auto-sync round. The run
# is one agent step, the same restricted session the round's step runs (AutoSync::Agent; Brain's MCP alone, no shell, no
# file tool, no bypass flag), with the pipeline's prompt `dump` on the inbox instead of `update`; what the session
# learned is recorded as P4-10 records a resume's, and the run's own token is revoked with the step, however it ended.
# An empty inbox is said and skipped; with no agent available the step is the round's warning, "agente indisponível"
# (G-06).
module InboxDump
  KIND = "inbox_dump"

  # How long a dump that ended is still news on a page that is not the dump's: the reader shows the card while the dump
  # runs and for one hour past its end. The caixa keeps `last`, however old, so a finished dump's result stays reachable
  # where the owner pressed.
  NEWS_WINDOW = 1.hour

  class << self
    # The kind, defined when the app is prepared (config/initializers/inbox_dump.rb), so `Run.start` knows it before
    # anything references this file, and again after a reload in development, when Run comes back empty.
    def define
      Run.define KIND.to_sym, as: :owner_act, voice: :system do
        step(:agent) { |run| InboxDump.agent_step(run) }
      end
    end

    # Starts a dump now, for the owner in person or an agent relaying his words; an agent alone and an unattended run
    # are the kind's refusal (ADR-0003). A second dump waits for the one under way: the check and the start hold the
    # kind's lock together (Run::Lock.hold_kind), so two presses racing cannot both pass it. Answers the run.
    def start_now
      Run::Lock.hold_kind(KIND) do
        if active
          raise Brain::Error::Validation.new(I18n.t("inbox_dump.refusals.running"), field: "run")
        else
          Run.start(KIND.to_sym)
        end
      end
    end

    # The dump under way (queued, or running with a process holding it), or nil: while one is, the button waits. An
    # interrupted one, which no process holds, is the owner's to take up or cancel on the run's page.
    def active
      Run.where(kind: KIND, status: Run::STATUSES.values_at(:queued, :running)).order(id: :desc).to_a.find { !it.interrupted? }
    end

    # The last dump, whatever its state: the card the caixa shows, as Rotina shows the last round.
    def last
      Run.includes(:steps).where(kind: KIND).order(id: :desc).first
    end

    # The last dump that ended within `window`: the card the reader may still show, since the reader is not the dump's
    # page. A run ends with `finished_at`, but a failed one gets none, so its last change stands in.
    def ended_within(window)
      Run.includes(:steps).where(kind: KIND)
        .where("COALESCE(runs.finished_at, runs.updated_at) > ?", window.ago)
        .order(id: :desc).first
    end

    # The agent step on the inbox: the same step the round's runs (AutoSync::Agent's limits and words), judged by what
    # is left in the inbox at its end, since the dump's own measure is the inbox and not the sources.
    def agent_step(run)
      raise Run::Skipped, I18n.t("inbox_dump.steps.agent.empty") unless Original.inbox.exists?

      if (harness = AutoSync.agent).nil?
        raise Run::Warning, I18n.t("inbox_dump.agent.unavailable", reason: unavailable_reason)
      end

      token = AccessToken.issue_run(name: I18n.t("inbox_dump.agent.token_name", run: run.code), expires_at: AccessToken::RUN_LIFETIME.from_now)
      begin
        run.record_harness(harness)
        result = Harness::Session.run(harness, prompt: prompt(run), url: Harness.machine.base_url, token: token.token, run:)

        unless result.ok
          raise Run::Failure, I18n.t(result.timed_out ? "runs.kinds.inbox_dump.failures.timed_out" : "runs.kinds.inbox_dump.failures.exit")
        end

        run.record_session(result.session)
        if (questions = Question.record_denials(result.denials, run:)).any?
          raise Run::Ask, I18n.t("inbox_dump.agent.asked", count: questions.size)
        end

        done_words
      rescue Harness::Refused => refused
        raise Run::Failure, Harness::Kinds.message_for(refused)
      ensure
        token.revoke
      end
    end

    # What the agent is told in a dump: the pipeline's rules are the prompt `dump`, and the prompt as a whole is past
    # the cap every text Brain sends takes (Harness::Restriction::PROMPT_MAX), so the run names it, for the agent to
    # ask of Brain's MCP server (`prompts/get`, where `brain skill install` puts it too), then the run's id, so the
    # questions it asks carry the run for a later answer.
    def prompt(run)
      I18n.t("inbox_dump.prompt", run: run.code)
    end

    private
      def done_words
        if (remaining = Original.inbox.count).positive?
          I18n.t("inbox_dump.agent.done", count: remaining)
        else
          I18n.t("inbox_dump.agent.done_empty")
        end
      end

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
