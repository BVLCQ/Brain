# Where a form's token is kept (ADR-0035 item 6): in the owner's session at the computer, as Rails keeps it, and worked out from the
# phone's own session at its door, where there is no other. So the token of one phone's page is worth nothing to another.
class Phone::FormTokens < ActionController::RequestForgeryProtection::SessionStore
  def fetch(request)
    if (visit = request.env[PhonePortGuard::VISIT])
      of(visit.device) if visit.device&.let_in?
    else
      super
    end
  end

  def store(request, token) = (super unless request.env.key?(PhonePortGuard::VISIT))

  def reset(request) = (super unless request.env.key?(PhonePortGuard::VISIT))

  private
    def of(device)
      Base64.urlsafe_encode64(OpenSSL::HMAC.digest("SHA256", Rails.application.key_generator.generate_key("phone form tokens"), device.session_digest), padding: false)
    end
end
