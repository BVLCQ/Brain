# Saúde (B-07, spec/08 §6; the owner's pick D of `cfg-saude`): what asks for a fix in cards, with its button, and the
# rest folded in one line. Its JSON face is the one `brain health --json` and `brain_health` read, so an agent's token
# with the read scope reads it too; every fix stays the owner's (Health::Fix).
class Configurations::HealthController < Configurations::BaseController
  allow_agent_access only: :show
  before_action :require_read_scope, only: :show, unless: -> { Current.presence == "owner" }

  def show
    @report = Health::Report.current
  end

  private
    def require_read_scope
      token = Brain::BearerAuth.verify(Brain::BearerAuth.extract_bearer(request.authorization))

      unless token.scope?("read")
        error = Brain::Error::ForbiddenPresence.new
        render json: { ok: false, error: error.to_h }, status: error.status
      end
    rescue MCP::Server::OAuth::InvalidTokenError
      head :unauthorized
    end
end
