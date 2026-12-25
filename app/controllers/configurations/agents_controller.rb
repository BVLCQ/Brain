# Agentes (F-09, the owner's pick C of `cfg-agentes`): the agents Brain connects, listed with what detection found
# (it highlights, the owner's click connects, U4), one of them in the detail with its live job, its scopes and its config
# folder, or "Outro agente…" with the address an agent of any other kind connects to; then the tokens the owner issued
# (P4-01). A token is never shown after the answer that made it: Brain keeps only its digest.
class Configurations::AgentsController < Configurations::BaseController
  OTHER = "outro".freeze

  def show
    load_agents
  end

  private
    def load_agents
      @roster = Harness::Roster.new
      @other_agent = params[:agente] == OTHER
      @entry = @roster.pick(params[:agente]) unless @other_agent
      @rules = @entry.harness.readable_rules if @entry
      set_skills if @entry
      @mcp_url = "#{request.base_url}/mcp"
      @access_tokens = AccessToken.active.includes(:harness).order(created_at: :desc, id: :desc).to_a
      @draft ||= AccessToken.new(scopes: AccessToken::DRAFT_SCOPES)
    end

    # The extensions' skills Conectar would write, or, for a connected agent, those it does not have yet.
    def set_skills
      @skills = Extension::Skills.offered
      if @entry.connected? && @skills.any?
        consented = @entry.harness.consented_skills
        @skills = @skills.reject { consented.include?(it.token) }
      end
    end
end
