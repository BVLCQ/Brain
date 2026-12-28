# A step of a live job that a connected agent does (F-08, L-11, D-10): the round's (AutoSync::Agent), the inbox's
# (InboxDump) and the setup's (Setup::Draft). The agent is the first connected one Brain can restrict, under
# Harness::Restriction, with a token of the step's own: `unattended`, revoked when the step ends, however it ended. What the
# session learned is recorded as P4-10 records a resume's: its id on the run, and each permission it was denied as a
# question for the owner, which ends the step as one that asked.
#
# With no agent to run, the step ends with a warning, "agente indisponível" (G-06). A refusal on the way, a timeout or an
# agent that stopped fails it in the owner's words. `scope` is where the caller's words are (`token_name`, `unavailable`,
# `asked`); the failures are its kind's.
#
# With `tools: Harness::Restriction::NO_TOOLS` the agent only answers: the prompt has all it may read, no token is made, it can
# call nothing, and a tool it asked for anyway is no question for the owner. `connectors` are the read tools of his own connectors,
# which only a round hands over (AutoSync::Agent): the inbox's step and the setup's never do.
class Harness::AgentStep
  # Why no agent can run now, or nil when one can: nothing connected, or the first connected one Brain cannot restrict, with
  # its own reason.
  def self.unavailable_reason(tools: nil)
    if agent(tools:)
      nil
    elsif (other = AutoSync.agent)
      I18n.t("auto_sync.agent.unrestrictable", agent: other.name, reason: I18n.t("harnesses.refusals.needs_tools"))
    elsif (other = AutoSync.unrestrictable_agent)
      I18n.t("auto_sync.agent.unrestrictable", agent: other.name, reason: I18n.t("harnesses.refusals.cannot_restrict"))
    else
      I18n.t("auto_sync.agent.none_connected")
    end
  end

  # The first connected agent that can do such a step.
  def self.agent(tools: nil)
    if tools == Harness::Restriction::NO_TOOLS
      Harness.order(:id).to_a.find { it.connected? && it.agent.toolless? }
    else
      AutoSync.agent
    end
  end

  def initialize(run, scope:)
    @run, @scope = run, scope
  end

  # The name its token signs with: who the agent's events in this step say did them.
  def signer
    I18n.t("#{@scope}.token_name", run: @run.code)
  end

  # Runs the agent on `prompt`. Once it exited cleanly and left no question, the block judges what it did, and its words
  # are the step's; it is given the session's result, for a step whose work is the answer itself.
  def perform(prompt, tools: nil, connectors: [])
    harness = self.class.agent(tools:) or raise Run::Warning, I18n.t("#{@scope}.unavailable", reason: self.class.unavailable_reason(tools:))

    toolless = tools == Harness::Restriction::NO_TOOLS
    token = AccessToken.issue_run(name: signer, expires_at: AccessToken::RUN_LIFETIME.from_now) unless toolless
    begin
      @run.record_harness(harness)
      result = Harness::Session.run(harness, prompt:, url: Harness.machine.base_url, token: token&.token, run: @run, tools:, connectors:)
      raise Run::Failure, failure_of(result, harness) unless result.ok

      @run.record_session(result.session)
      if !toolless && (questions = Question.record_denials(result.denials, run: @run)).any?
        raise Run::Ask, I18n.t("#{@scope}.asked", count: questions.size)
      end

      yield result
    rescue Harness::Refused => refused
      raise Run::Failure, Harness::Kinds.message_for(refused)
    ensure
      token&.revoke
    end
  end

  private
    def failure_of(result, harness)
      if result.stopped
        I18n.t(result.stopped, scope: "harnesses.refusals", agent: harness.name)
      else
        I18n.t(result.timed_out ? "timed_out" : "exit", scope: "runs.kinds.#{@run.kind}.failures", code: result.exit_code)
      end
    end
end
