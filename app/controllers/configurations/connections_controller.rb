# Conexões (ADR-0007): Google is reached only through the agent's own connector; Brain holds no Google client.
class Configurations::ConnectionsController < Configurations::BaseController
  def show
    @agent_names = Harness.connected.order(:name).pluck(:name)
  end
end
