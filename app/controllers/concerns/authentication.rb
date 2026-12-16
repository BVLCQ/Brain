# Who a request speaks for (spec/01 §8, L-02): the owner, on the session the launcher's code opened, or an agent, on a
# bearer token. Presence comes from that session or token, never from input.
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :require_authentication
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
    end

    # For pages and acts that are the owner's alone until their command declares its presences (P3-01): an agent's token
    # passes authentication on the JSON face, whatever its scopes, and is refused here before anything is read or run.
    def require_owner(**options)
      before_action :require_owner_presence, **options
    end
  end

  private
    def require_authentication
      resume_owner_session || authenticate_by_token || start_preview_session || request_authentication
    end

    def resume_owner_session
      if session[:owner]
        Current.presence = "owner"
      end
    end

    # The command layer's JSON face answers agents (ADR-0002); its actions check the token's scopes themselves.
    def authenticate_by_token
      if request.format.json? && (token = Brain::BearerAuth.extract_bearer(request.authorization))
        Brain::BearerAuth.verify(token)
      end
    rescue MCP::Server::OAuth::InvalidTokenError
      nil
    end

    # The bakery-demo preview signs its demo owner in on arrival (Q-09 A). The switch is BRAIN_PREVIEW=1, which only
    # the preview's environment sets; an install never does.
    def start_preview_session
      if Rails.configuration.x.preview
        start_owner_session
      end
    end

    def require_owner_presence
      unless Current.presence == "owner"
        error = Brain::Error::ForbiddenPresence.new

        respond_to do |format|
          format.json { render json: { ok: false, error: error.to_h }, status: error.status }
          format.any { head error.status }
        end
      end
    end

    def request_authentication
      respond_to do |format|
        format.html { render "sessions/required", status: :unauthorized, layout: "public" }
        format.json do
          render json: { ok: false, error: { code: "unauthorized", message: t("sessions.required.body") } }, status: :unauthorized
        end
      end
    end

    def start_owner_session
      reset_session
      session[:owner] = true
      Current.presence = "owner"
    end
end
