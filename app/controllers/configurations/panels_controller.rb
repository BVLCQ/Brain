# A section of Configurações an extension registers (spec/11 §3, P2-12), after the Core's own, while the extension is
# on: the page header is the Core's, the panel's content is the extension's template. The owner's alone, like every page
# (#221). The panel of an extension that is off is no page (404), and says so with the menu beside it: he may have turned
# it off in another tab, with the panel open here (P2-17). Nothing of the extension runs to say it.
class Configurations::PanelsController < Configurations::BaseController
  include ExtensionAnswers

  def show
    path = "/configuracoes/#{params[:panel]}"
    @panel = Brain::Extensions.registry.entries(:settings_panel).find { it.attributes[:path] == path }
    raise ActionController::RoutingError, "no settings panel at #{path}" unless @panel
    return render(:off, formats: :html, status: :not_found) unless Brain::Extensions.on?(@panel.extension)

    with = @panel.attributes[:with]
    @model = answer_of(@panel.extension) { Brain::Extensions.asking(@panel.extension) { with.constantize.call } } if with
  end
end
