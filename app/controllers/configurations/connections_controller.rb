# Conexões (ADR-0007), the owner's pick C of `cfg-conexoes` ("Lista e detalhe"): the connection on the left —
# Google, by the owner's agent — and its whole detail on the right. Brain holds no Google client, token or key:
# everything goes through the agent's own connector, and what Brain knows of it is the probe's stored answer
# (Connections::Probe): each door's availability with its reason, the tools with the inputs the probe read, and the
# capability notes those inputs carry — never the connector's name.
class Configurations::ConnectionsController < Configurations::BaseController
  def show
    @probe = Connections::Probe.latest(Connections::Probe::CONNECTION)
    @probe_active = Connections::Probe.probe_active?
    @google_on = Brain::Extensions.on?(Connections::Probe::CONNECTION)
    @agent_names = Harness.connected.order(:name).pluck(:name)
    @doors = @google_on ? DoorSetting.of(extension_doors) : DoorSetting.none
    # The last probe's job stays on the screen, done or failed (E-12): its card is the screen's memory of the run,
    # and Tentar de novo is there when it failed. A newer probe replaces it.
    @probe_run = Run.where(kind: "connection_probe").order(:id).last
  end

  private
    def extension_doors
      Brain::Extensions.registry.manifest(Connections::Probe::CONNECTION).doors.keys
    end
end
