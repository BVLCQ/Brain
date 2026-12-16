# The Phase 0 probe of the command layer (ADR-0002): the one face agents reach today, from the CLI and through /mcp. It
# checks the token and its scopes itself.
class CommandProbesController < ApplicationController
  allow_agent_access

  before_action :authenticate_json_bearer!, if: -> { request.format.json? }
  before_action :require_write_scope!, only: :create, if: -> { request.format.json? }

  def index
    @items = CommandProbeStore.list
    response.set_header("X-Brain-Controller", "CommandProbesController#index")

    respond_to do |format|
      format.html
      format.json do
        render json: {
          ok: true,
          data: { items: @items, count: @items.size },
          summary: I18n.t("command_probes.summaries.listed", count: @items.size)
        }
      end
    end
  end

  def create
    via = request.format.json? ? request.headers["X-Brain-Via"].presence || "api" : "html"
    ok, item, error_message = CommandProbeStore.create(
      title: probe_params[:title],
      note: probe_params[:note],
      via: via
    )
    response.set_header("X-Brain-Controller", "CommandProbesController#create")

    respond_to do |format|
      if ok
        format.html { redirect_to command_probes_path, notice: I18n.t("command_probes.summaries.created", code: item[:code], title: item[:title]) }
        format.json do
          render json: {
            ok: true,
            data: item,
            summary: I18n.t("command_probes.summaries.created", code: item[:code], title: item[:title])
          }, status: :created
        end
      else
        format.html do
          @items = CommandProbeStore.list
          @error = error_message
          render :index, status: :unprocessable_entity
        end
        format.json do
          render json: {
            ok: false,
            error: { code: "validation", field: "title", message: error_message }
          }, status: :unprocessable_entity
        end
      end
    end
  end

  private

  def probe_params
    params.fetch(:command_probe, {}).permit(:title, :note)
  end

  def verified_request?
    super || (request.format.json? && current_access_token.present?)
  end

  def current_access_token
    return @current_access_token if defined?(@current_access_token)

    raw = Brain::BearerAuth.extract_bearer(request.headers["Authorization"])
    @current_access_token = raw ? Brain::BearerAuth.verify(raw) : nil
  rescue MCP::Server::OAuth::InvalidTokenError
    @current_access_token = nil
  end

  def authenticate_json_bearer!
    return if current_access_token.present?

    render json: {
      ok: false,
      error: { code: "unauthorized", message: I18n.t("command_probes.errors.unauthorized") }
    }, status: :unauthorized
  end

  def require_write_scope!
    return if current_access_token&.scope?("write")

    render json: {
      ok: false,
      error: { code: "forbidden_presence", message: I18n.t("command_probes.errors.forbidden_write") }
    }, status: :forbidden
  end
end
