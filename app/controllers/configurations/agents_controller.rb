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
      @rules = rules_of(@entry.harness) if @entry
      @mcp_url = "#{request.base_url}/mcp"
      @access_tokens = AccessToken.active.includes(:harness).order(created_at: :desc, id: :desc).to_a
      @draft ||= AccessToken.new(scopes: AccessToken::DRAFT_SCOPES)
    end

    # What the agent may do outside Brain, or nil when its file cannot be read.
    def rules_of(harness)
      harness.held_rules
    rescue Harness::Refused
      nil
    end
end
