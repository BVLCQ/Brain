# Criar com seu agente (spec/11 §10, P7-04; the owner's pick A of `ext-criar`, "Quatro quadros"): the four steps of an extension of
# his own, and the request that starts them, for him to write and hand his agent. Brain starts no agent for it: a run of Brain's has no
# files and no shell (R9), and a package is files on his computer. The page sends nothing and keeps nothing.
class Configurations::ExtensionRequestsController < Configurations::BaseController
  def show
    @request = t(".request")

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: { request: @request } } }
    end
  end
end
