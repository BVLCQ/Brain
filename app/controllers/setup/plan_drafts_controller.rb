# Pedir o rascunho (`p`) on Objetivos e projetos: what he described or his file is kept as an original, and his agent drafts the
# tree from it (Setup::PlanDraft). With no agent it is only kept, and he asks later, by the original. Descartar puts a draft out
# of sight, and Ver o rascunho de novo brings it back. No command: only he, in person, asks, and a draft changes nothing.
class Setup::PlanDraftsController < Setup::BaseController
  include RefusedOnPage

  def create
    if params[:original]
      Setup::PlanDraft.start_now(params[:original].to_s)
      redirect_to step.path, status: :see_other
    elsif plan_request.save
      ask
    else
      @setup = Setup.new
      load_step step, form: plan_request
      render "setup/steps/show", status: :unprocessable_entity
    end
  end

  def update
    draft.stand("waiting")
    redirect_to step.path, status: :see_other
  end

  def destroy
    draft.stand("discarded")
    redirect_to step.path, status: :see_other, notice: t("setup.plan_drafts.destroy.done")
  end

  private
    def step = Setup::PlanDraft.step
    def draft = Setup::PlanDraft.find(params[:draft])

    # It is kept already, so whatever stops the request now, he is told where it is.
    def ask
      code = plan_request.original.code

      if Setup::PlanDraft.unavailable_reason
        redirect_to step.path, status: :see_other, notice: t("setup.plan_requests.create.kept", code:)
      else
        Setup::PlanDraft.start_now(code)
        redirect_to step.path, status: :see_other, notice: t("setup.plan_requests.create.asked", code:)
      end
    rescue Brain::Error => refusal
      redirect_to step.path, status: :see_other, alert: t("setup.plan_requests.create.refused", reason: refusal.message, code:)
    end

    # A file field left empty sends an empty text.
    def plan_request
      @plan_request ||= begin
        given = params.expect(plan_request: %i[ way description file ]).to_h.symbolize_keys
        Setup::PlanRequest.new(**given, file: given[:file].presence_in([ given[:file] ].grep(ActionDispatch::Http::UploadedFile)))
      end
    end
end
