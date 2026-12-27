# The check of the Google connector of his agent, on Conectores e fontes: Conexões' own probe (ADR-0007, Connections::Probe),
# pressed and followed here. Brain signs in to nothing and calls no connector: his agent answers which tools it has, and the
# kinds of source are looked for in that answer, by the names the extension gives that agent's tools.
class Setup::ConnectorCheck
  # Why no agent can answer now, in words, or nil when one can.
  def unavailable
    @unavailable ||= Harness::AgentStep.unavailable_reason(tools: Harness::Restriction::NO_TOOLS)
  end

  # The last probe's job, while it runs or when it brought no answer: one that ended well is told by what it found.
  def run
    @run ||= Run.where(kind: "connection_probe").includes(:steps).order(:id).last.then { it unless it&.succeeded? }
  end

  def busy? = Connections::Probe.probe_active?

  # The last answer Brain could read, which a check that failed or was canceled since does not take away.
  def answer
    @answer ||= Connections::Probe.where(connection: Connections::Probe::CONNECTION, status: "ok").order(:created_at, :id).last
  end

  # Who gave that answer, or nil when nobody recorded it.
  def answered_by
    @answered_by ||= answer&.harness
  end

  # The other agents connected: each reads by a connector of its own, and that answer says nothing of it.
  def others = Harness.connected.where.not(id: answered_by).order(:name).pluck(:name)

  # Of these kinds, the ones the connector answers for, each with whether every tool that reads it was in the answer. None once
  # the agent that answered is not connected: what it has says nothing of another's.
  def findings(kinds)
    kinds.filter_map do |kind|
      tools = kind.extension == Connections::Probe::CONNECTION && agent&.connected? ? kind.tools_for(agent.agent_kind) : []
      [ kind, (tools - answer.tool_names).empty? ] if tools.any?
    end
  end

  private
    def agent
      @agent ||= answered_by || Doors::AgentRun.agent
    end
end
