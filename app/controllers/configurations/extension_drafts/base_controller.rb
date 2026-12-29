# One draft of the agent's, by its name, over Criar com seu agente (P7-06d).
class Configurations::ExtensionDrafts::BaseController < Configurations::BaseController
  include OverDrafts

  rescue_from Brain::Error, with: :refuse

  private
    def draft_name = params[:extension_draft_name]
    def draft = Extension::Draft.find(draft_name) || Brain::Extensions::Declarative.refuse(:draft_gone)

    def refuse(refusal) = redirect_to(draft_page, status: :see_other, alert: refusal.message)
end
