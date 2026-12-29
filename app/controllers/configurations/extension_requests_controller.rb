# Criar com seu agente (spec/11 §10, P7-04, P7-06d; the owner's pick A of `ext-criar`, "Quatro quadros"): the four steps of an extension of
# his own, from the request he hands his agent to the draft it wrote, judged as its files are now. Brain starts no agent for it: a run of
# Brain's has no files and no shell (R9), and a package is files on his computer.
#
# With no draft named, the page is at the last one that changed, by its own address, so another draft that changes later does not take its
# place under him. "Pedir outra" is the first state again (`pedir`). The JSON is what the page asks to know whether to draw itself again.
class Configurations::ExtensionRequestsController < Configurations::BaseController
  include OverDrafts

  def show
    respond_to do |format|
      format.html do
        latest = Extension::Draft.all.first unless params.key?(:rascunho) || params.key?(:pedir)
        latest ? redirect_to(settings_extension_request_path(rascunho: latest)) : show_drafts
      end
      format.json { render json: { ok: true, data: { request: t(".request"), drafts: Extension::Draft.all.map(&:name), signature: drafts_signature } } }
    end
  end
end
