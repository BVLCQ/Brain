# A connected agent's scopes on Agentes (F-03, the owner's pick C): the Retransmitir and Escrita switches. A change gives
# the agent a new token with the new scopes, in its token file, and revokes the old one (Harness::Connectable). The
# owner's in person, as every token is.
class Configurations::AgentScopesController < Configurations::BaseController
  include AgentScoped

  def update
    scopes = Harness.scopes(relay: chosen?(:relay), write: chosen?(:write))

    if @harness.change_scopes(scopes)
      back_to_agent notice: t("configurations.agent_scopes.update.done", agent: @harness.name)
    else
      back_to_agent notice: t("configurations.agent_scopes.update.unchanged", agent: @harness.name)
    end
  end

  private
    # Reading is always given; relaying and writing are the owner's switches. Nothing else is a scope here.
    def chosen?(scope)
      params.expect(scopes: %i[ relay write ])[scope] == "1"
    end
end
