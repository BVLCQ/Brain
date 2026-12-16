# Agentes (F-09): the connected agents, what Brain installed for each, and how many live tokens each holds. A token
# is never shown: Brain keeps only its digest.
class Configurations::AgentsController < Configurations::BaseController
  def show
    @harnesses = Harness.order(:name).to_a
    @live_tokens = AccessToken.active.group(:harness_id).count
  end
end
