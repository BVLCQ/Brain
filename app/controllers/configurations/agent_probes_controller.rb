# Testar agora on Agentes (spec/07 §6 step 5): a live job that calls Brain through the agent's own registration, the way
# the agent would (Harness::Probe). The owner's in person, as Conectar is.
class Configurations::AgentProbesController < Configurations::BaseController
  include AgentScoped

  def create
    @harness.start_test(url: request.base_url)
    back_to_agent notice: t("configurations.agent_probes.create.started", agent: @harness.name)
  end
end
