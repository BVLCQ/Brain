# Conectar and Desconectar on Agentes (F-09, spec/07 §6). Conectar starts a live job the agent's detail follows; the
# owner may leave while it runs. Desconectar takes away what Brain installed for the agent, behind the browser's
# confirmation, and revokes its token. Both are the owner's in person: Conectar issues a token (Harness::Connectable).
class Configurations::AgentConnectionsController < Configurations::BaseController
  include AgentScoped

  def create
    @harness.connect(scopes: Harness.scopes(relay: chosen?(:relay), write: chosen?(:write)), url: request.base_url)
    back_to_agent notice: t("configurations.agent_connections.create.started", agent: @harness.name)
  end

  # The token is revoked whatever stays behind; what the home would not give up is said, so the owner can fix it and
  # press Desconectar again.
  def destroy
    if (kept = @harness.persisted? ? @harness.disconnect : []).any?
      # With only the rules left there is no Desconectar to press again: Tirar takes them.
      back_to_agent alert: t(@harness.connected? ? "configurations.agent_connections.destroy.partial" : "configurations.agent_connections.destroy.rules_left", agent: @harness.name, why: Harness::Kinds.message_for(kept.first))
    else
      back_to_agent notice: t("configurations.agent_connections.destroy.done", agent: @harness.name)
    end
  end

  private
    # Reading is always given; relaying and writing are the owner's ticks (F-03). Nothing else is a scope here.
    def chosen?(scope)
      params.expect(connection: %i[ relay write ])[scope] == "1"
    end
end
