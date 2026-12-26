# Sondar on Conexões (spec/06 §4, E-12, P6-01a): the owner's live job that asks his agent for its connector's Google
# tools. The owner's in person, as Conectar is; the run kind refuses every other voice itself. While a probe run of
# the connection is unfinished, Sondar stands disabled on Conexões and a second one is refused — the prototype's
# `iniciar` never starts a second job (E-12). The check and the start are the kind's own, in one transaction
# (Connections::Kinds.start_probe), so two presses in the same instant start one run. The setup's Conectores e fontes has the
# same button, which comes back there (`return_to`).
class Configurations::ConnectionProbesController < Configurations::BaseController
  def create
    if Connections::Kinds.start_probe
      redirect_to back_to(settings_connections_path), status: :see_other, notice: t("configurations.connection_probes.create.started")
    else
      redirect_to back_to(settings_connections_path), status: :see_other, alert: t("configurations.connection_probes.create.already_running")
    end
  end
end
