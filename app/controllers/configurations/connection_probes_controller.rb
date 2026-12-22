# Sondar on Conexões (spec/06 §4, E-12, P6-01a): the owner's live job that asks his agent for its connector's Google
# tools. The owner's in person, as Conectar is; the run kind refuses every other voice itself. While a probe run of
# the connection is unfinished, Sondar stands disabled on Conexões and a second one is refused here — the prototype's
# `iniciar` never starts a second job (E-12).
class Configurations::ConnectionProbesController < Configurations::BaseController
  def create
    if Connections::Probe.probe_active?
      redirect_to settings_connections_path, alert: t("configurations.connection_probes.create.already_running")
    else
      Run.start(:connection_probe, arguments: { connection: Connections::Probe::CONNECTION })
      redirect_to settings_connections_path, notice: t("configurations.connection_probes.create.started")
    end
  end
end
