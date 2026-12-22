# The door run through the agent (spec/06 §2, N-07; P4-12): the Core starts the restricted agent with only that door's
# tools allowed (ADR-0007 §3), never Brain's own list beside them. The payload is already approved on its exact content
# (ADR-0003) and the prompt carries it; what the agent reports back, the egress register and the comparison with the
# payload are the door's own (spec/06 §2 steps 3–4, with the doors as they land, P6-01). The door is open only with the
# owner's consent and its extension on (O-07); an agent door whose declaration registered no tools is refused before
# anything starts, and so is a door of an extension that is off. The first connected harness Brain can restrict runs
# it, as Auto-sync's agent step does (F-08, L-11).
class Doors::AgentRun
  class << self
    # Runs `prompt` through the agent with exactly `door`'s declared tools. `token` is the run's own (an AccessToken
    # minted for this run, in a file only the owner reads); nil refuses, for the door's presence rules are the caller's
    # to hold (ADR-0003: a run is unattended only where the door's declaration allows). Answers the session's result,
    # as Harness::Session does.
    def call(door, prompt:, token:, session: nil, harness: nil)
      setting = DoorSetting.find_by(door: door.to_s)
      raise Brain::Error::NotFound, I18n.t("configurations.doors.refusals.unknown") unless setting&.extension
      raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.closed", door: setting.title), field: "door") unless setting.open?
      raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.no_token"), field: "door") if token.blank?

      tools = setting.tools
      raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.no_tools", door: setting.title), field: "door") if tools.blank?

      # The probe's verdict stands in the run (P6-01a, spec/06 §2): a connection whose last ok probe no longer lists
      # a declared tool refuses the run, with the tools named — they cannot vanish between probe and run unnoticed.
      # A connection never probed, or whose probe failed, is not judged here; the exact-payload approval still is.
      if (missing = Connections::Probe.missing_tools(tools, setting.extension))
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.missing_tools", door: setting.title, tools: missing.join(", ")), field: "door")
      end

      run_for(harness, prompt:, token:, session:, tools:)
    end

    private
      def run_for(harness, prompt:, token:, session:, tools:)
        harness ||= Harness.order(:id).to_a.select(&:connected?).find { it.agent.restrictable? }
        raise Brain::Error::Validation.new(I18n.t("configurations.doors.refusals.no_agent"), field: "door") unless harness

        Harness::Session.run(harness, prompt:, url: Harness.machine.base_url, token:, session:, tools:)
      rescue Harness::Refused => refused
        raise Brain::Error::Validation.new(Harness::Kinds.message_for(refused), field: "door")
      end
  end
end
