# A section of Configurações an extension registers (spec/11 §3, P2-12), after the Core's own, while the extension is
# on: the settings menu and the page header are the Core's, the panel's content is the extension's template. The
# owner's alone, like every page (#221); the panel of an extension that is off is no page.
class Configurations::PanelsController < Configurations::BaseController
  include ExtensionAnswers

  def show
    path = "/configuracoes/#{params[:panel]}"
    @panel = Brain::Extensions.slots(:settings_panel).find { it.attributes[:path] == path }
    raise ActionController::RoutingError, "no settings panel at #{path}" unless @panel

    with = @panel.attributes[:with]
    @model = answer_of(@panel.extension) { Brain::Extensions.asking(@panel.extension) { with.constantize.call } } if with
  end
end
