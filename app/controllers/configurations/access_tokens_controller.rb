# Tokens the owner issues and revokes in person on Configurações › Agentes (spec/03 §3, F-03, P4-01). Neither is a
# command: no token, relaying the owner or not, may mint or widen one, so both stay the owner's session's alone
# (Authentication). A new token is shown once, in the answer to the click that made it, and never stored or kept by a
# cache: Brain keeps only its digest.
class Configurations::AccessTokensController < Configurations::AgentsController
  # "Outro agente…" asks for one too, and shows it in its own card (`other`); the token's record says it came from there.
  def create
    @other = params[:other] == "1"
    @issued = AccessToken.issue(name: token_params[:name], scopes: chosen_scopes, origin: (Harness::Roster::OTHER if @other))
    response.headers["Cache-Control"] = "no-store"
    load_agents

    respond_to do |format|
      format.turbo_stream
      format.html { show_agents status: :created }
    end
  rescue ActiveRecord::RecordInvalid => invalid
    @draft = invalid.record
    load_agents

    respond_to do |format|
      format.turbo_stream { render :create, status: :unprocessable_content }
      format.html { show_agents status: :unprocessable_content }
    end
  end

  # Takes effect on the token's next request, an open MCP session's included (Brain::BearerAuth).
  def destroy
    access_token = AccessToken.find(params[:id])
    access_token.revoke unless access_token.revoked?

    redirect_to settings_agents_path, notice: Gate::Line.say("configurations.access_tokens.destroy.revoked", name: access_token.name).to_s
  end

  private
    def token_params
      params.expect(access_token: %i[ name relay write ])
    end

    # Reading is always given; relaying and writing are the owner's ticks (F-03). Nothing else is a scope here.
    def chosen_scopes
      [ "read", *%w[ relay write ].select { token_params[it] == "1" } ]
    end

    def show_agents(status:)
      render "configurations/agents/show", status:
    end
end
