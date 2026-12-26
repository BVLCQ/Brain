# Aceitar e ajustar à mão (`a`): the draft's lines join, in the editor, the ones he had typed there, which came with the press.
# It writes nothing in the plan, whose one way in is the tree's gate (Setup::TreesController).
class Setup::PlanDraftAcceptancesController < Setup::BaseController
  include RefusedOnPage
  include Setup::TypedTree

  def create
    draft = Setup::PlanDraft.find(params[:draft])
    joined = draft.join(tree)
    draft.stand("taken")

    load_step step, form: joined
    @joined = draft
    respond_to do |format|
      format.html { render "setup/steps/show" }
      format.turbo_stream do
        render turbo_stream: [ *editor_streams(joined: @joined), turbo_stream.replace("setup-plan-draft", partial: "setup/steps/plan_draft") ]
      end
    end
  end
end
