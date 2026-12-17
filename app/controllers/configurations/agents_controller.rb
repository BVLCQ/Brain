# Agentes (F-09): the connected agents, what Brain installed for each, and the tokens the owner issued (P4-01). A token
# is never shown after the answer that made it: Brain keeps only its digest.
class Configurations::AgentsController < Configurations::BaseController
  def show
    load_agents
  end

  private
    def load_agents
      @harnesses = Harness.order(:name).to_a
      @live_tokens = AccessToken.active.group(:harness_id).count
      @access_tokens = AccessToken.active.includes(:harness).order(created_at: :desc, id: :desc).to_a
      @draft ||= AccessToken.new(scopes: AccessToken::DRAFT_SCOPES)
    end
end
