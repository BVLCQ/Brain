# The Phase 0 probe of the command layer (ADR-0002): one action answering HTML, JSON, the CLI and /mcp, kept as the
# smallest live proof of the layer. Its declarations are the first two entries of the catalog.
class CommandProbesController < ApplicationController
  command "probes.list", on: :index, kind: :read, example: {}, ui: true
  command "probes.create", on: :create, kind: :fact, owner_word: "the example command of development and test, which holds nothing of his", scope: :command_probe, ui: true,
    params: { title: { type: :string, required: true }, note: :string },
    irreversible: true,
    example: { title: "Conferir o forno", note: "Revisar a temperatura antes da primeira fornada" }

  def index
    @items = CommandProbeStore.list
    response.set_header("X-Brain-Controller", "CommandProbesController#index")

    respond_to do |format|
      format.html
      format.json
    end
  end

  def create
    ok, @item, error_message = CommandProbeStore.create(title: probe_params[:title], note: probe_params[:note], via: Current.via)
    response.set_header("X-Brain-Controller", "CommandProbesController#create")

    respond_to do |format|
      if ok
        format.html { redirect_to command_probes_path, notice: I18n.t("command_probes.summaries.created", code: @item[:code], title: @item[:title]) }
        format.json { render :create, layout: "command", status: :created }
      else
        format.html do
          @items = CommandProbeStore.list
          @error = error_message
          render :index, status: :unprocessable_entity
        end
        format.json { raise Brain::Error::Validation.new(error_message, field: "title") }
      end
    end
  end

  private
    def probe_params
      params.fetch(:command_probe, {}).permit(:title, :note)
    end
end
