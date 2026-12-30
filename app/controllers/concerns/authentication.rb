# Who a request speaks for (spec/01 §8, L-02): the owner, on the session the launcher's code opened, or an agent, on a
# bearer token. Presence comes from that session or token, never from input.
module Authentication
  extend ActiveSupport::Concern

  # Every action is the owner's alone unless it says otherwise. An agent's token passes authentication on any JSON
  # request, whatever its scopes, and is refused by the second check before anything is read or run, so a page with no
  # JSON face, or one added later, never runs its reads for an agent.
  included do
    include Paced

    before_action :require_authentication
    before_action :refuse_beyond_a_phone, if: -> { Current.from_a_phone? }
    before_action :require_owner_presence
  end

  class_methods do
    def allow_unauthenticated_access(**options)
      skip_before_action :require_authentication, **options
      skip_before_action :require_owner_presence, **options
    end

    # An action an agent calls with its token. A command opens its action itself (`command`, Commandable), and checks
    # the token's scope and voice; this is the lower door, for an action that has not declared a command and checks the
    # scopes itself.
    def allow_agent_access(**options)
      skip_before_action :require_owner_presence, **options
    end

    # The actions of this controller that the owner reads from his phone (N-14, Q-144): said by the controller itself, never by the one it
    # inherits from. A command is not named here: its own word opens it (`phone:`, Brain::Commands::Declaration).
    def phone_pages(*actions)
      @phone_pages = actions.map(&:to_s).freeze
    end

    # Whether a phone he let in may ask for the action, at this verb and address: what the door asks (Phone::Reach), and what is asked
    # again here of the action that runs. `params` are the path's.
    def open_to_a_phone?(action, verb:, params:)
      declaration = command_declarations[action]
      return declaration.phone? if declaration && declaration.controller_path == controller_path

      declaration.nil? && @phone_pages.to_a.include?(action)
    end
  end

  private
    # A bearer token on the JSON face decides who the request is, and the session cookie is ignored (L-02): an agent
    # that shares the owner's cookie jar speaks as the agent, never as the owner, and a token that does not verify is a
    # request with no one, not a fall back to the cookie.
    def require_authentication
      if nested_command?
        adopt_caller || request_authentication
      elsif (visit = request.env[PhonePortGuard::VISIT])
        resume_phone(visit) || request_authentication
      elsif bearer_presented?
        authenticate_by_token || request_authentication
      else
        resume_owner_session || start_preview_session || request_authentication
      end
    end

    # A command run inside another command's call (the facts of `inbox.artifact_write`), which Brain's own code alone
    # dispatches (BrainMcp::InternalDispatch.nested): it speaks as the caller the outer request authenticated.
    def nested_command?
      request.env.key?(BrainMcp::InternalDispatch::CALLER_KEY)
    end

    def adopt_caller
      request.env[BrainMcp::InternalDispatch::CALLER_KEY].each { |attribute, value| Current.public_send(:"#{attribute}=", value) }
      Current.presence
    end

    # The door has looked the device up already (Phone::Door), and nothing else speaks for the owner there.
    def resume_phone(visit)
      if visit.device&.let_in?
        Current.presence = "owner"
        Current.via = "phone"
        Current.device = visit.device
      end
    end

    # The door named this address already, and this asks of the action itself, so neither a rewritten verb nor a nested call gets past one.
    def refuse_beyond_a_phone
      verb = request.head? ? "GET" : request.request_method
      refuse_to_a_phone unless self.class.open_to_a_phone?(action_name, verb:, params: request.path_parameters)
    end

    # Each controller words its own refusals (a toast, the form back). What a phone may not do is said the same way by all of them.
    def rescue_with_handler(exception)
      if Current.from_a_phone? && exception.is_a?(Brain::Error::ForbiddenPresence) && !performed?
        refuse_to_a_phone
        true
      else
        super
      end
    end

    # "Faça no computador" (ADR-0035 item 9): a page of Brain's like any other, inside the frame that asked, or the refusal on the JSON face.
    def refuse_to_a_phone
      if request.format.json?
        error = Brain::Error::ForbiddenPresence.new(I18n.t("autonomy.refusals.phone"))
        render json: { ok: false, error: error.to_h }, status: error.status
      else
        @shell ||= set_shell unless turbo_frame_request?
        render "phones/refused", formats: :html, layout: turbo_frame_request? ? false : "application", status: :forbidden
      end
    end

    # A token on the JSON face, unless it is a tool's call, which was counted when it came to /mcp.
    def paced?
      bearer_presented? && !request.env.key?(BrainMcp::InternalDispatch::VIA_KEY)
    end

    def refuse_the_pace
      raise too_many
    end

    def bearer_presented?
      request.format.json? && Brain::BearerAuth.extract_bearer(request.authorization).present?
    end

    def resume_owner_session
      if session[:owner]
        Current.presence = "owner"
        Current.via = "ui"
      end
    end

    # The command layer's JSON face answers agents (ADR-0002). The token gives the request its presence, its scopes and
    # the name its events carry (F-04, L-02), all from one lookup; a declared command checks them (Commandable), and any
    # other action refuses the presence below. How the call came in is the transport's to say: /mcp marks the requests it
    # dispatches in the Rack env (BrainMcp::InternalDispatch), which no HTTP header can reach, and every other is the CLI's.
    def authenticate_by_token
      if (credential = bearer_token)
        Current.presence = credential.presence
        Current.scopes = credential.scopes
        Current.actor_name = credential.signer
        Current.via = request.env[BrainMcp::InternalDispatch::VIA_KEY] == "mcp" ? "mcp" : "cli"
      end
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
      Current.via = "ui"
    end
end
