# The "Autorizar" page `brain auth login` opens (spec/03 §3, P4-01): the owner's session only, a form with CSRF like any
# other. The terminal made its token and sent only the digest; Autorizar issues it by that digest, as the owner's act in
# person, and sends the browser back to the terminal's loopback listener with the one-time state alone.
class Configurations::AgentAuthorizationsController < Configurations::BaseController
  # The form posts here and the answer sends the browser on to the terminal: the policy's form-action covers each hop of
  # a form's redirects, so this page's lets the one loopback origin the request names, and no other.
  content_security_policy only: :new do |policy|
    policy.form_action :self, *authorization.loopback_origin
  end

  # A request out of shape is a page that says so, with nothing to click (the owner's pages answer 200, OwnerGuardTest).
  def new
    render :invalid unless authorization.valid?
  end

  def create
    if authorization.valid?
      AccessToken.issue(digest: authorization.digest, name: authorization.label || t("configurations.agent_authorizations.create.default_name"), scopes: chosen_scopes)
      redirect_to authorization.callback_url, allow_other_host: true, status: :see_other
    else
      render :invalid, status: :bad_request
    end
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique
    # The digest is already a token's: this request was authorized before, and a second click issues nothing. Two clicks
    # at once pass the validation together, and the unique index stops the second.
    @already = true
    render :invalid, status: :unprocessable_content
  end

  private
    def authorization
      @authorization ||= AgentAuthorization.from(params)
    end
    helper_method :authorization

    # Reading is always given; relaying and writing are the owner's ticks on this page (F-03), never the terminal's.
    def chosen_scopes
      ticks = params[:scopes].is_a?(ActionController::Parameters) ? params[:scopes] : {}
      [ "read", *%w[ relay write ].select { ticks[it] == "1" } ]
    end
end
