# Conexões (ADR-0007), the owner's pick C of `cfg-conexoes` ("Lista e detalhe"): the connection on the left —
# Google, by the owner's agent — and its whole detail on the right. Brain holds no Google client, token or key:
# everything goes through the agent's own connector, and what Brain knows of it is the probe's stored answer
# (Connections::Probe): each door's availability with its reason, the tools with the inputs the probe read, and the
# capability notes those inputs carry — never the connector's name.
class Configurations::ConnectionsController < Configurations::BaseController
  # The door-run rows the connection's page shows: the recent ones, not the register whole (Privacidade's).
  REGISTER_ROWS = 10

  def show
    @probe = Connections::Probe.latest(Connections::Probe::CONNECTION)
    @probed = @probe&.harness
    @probe_active = Connections::Probe.probe_active?
    @google_on = Brain::Extensions.on?(Connections::Probe::CONNECTION)
    @runner = Doors::AgentRun.agent
    @agent_names = Harness.connected.order(:name).pluck(:name)
    @doors = @google_on ? google_doors : DoorSetting.none
    # The last probe's job stays on the screen, done or failed (E-12): its card is the screen's memory of the run,
    # and Tentar de novo is there when it failed. A newer probe replaces it.
    @probe_run = Run.where(kind: "connection_probe").order(:id).last
    # What left through this connection's doors (P6-01c, ADR-0007): the register's door runs, the newest ten, with
    # the agent each names read at once. The whole register is Privacidade's; this is the connection's own part of it.
    @register = EgressEntry.door_runs.where(door: @doors.map(&:door)).includes(:harness).reverse_order.limit(REGISTER_ROWS).to_a
  end

  private
    # Every door that goes by the connector, whichever extension declares it: the google extension's own, Foco's and the folders' too.
    def google_doors = DoorSetting.listed.select { it.tools.to_a.grep(Connections::Probe::GOOGLE_TOOL).any? }
end
