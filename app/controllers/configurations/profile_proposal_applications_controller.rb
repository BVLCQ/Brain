# Aplicar (a), on the change an agent proposed to the profile (C-10): the owner's act, in person or relayed with his
# words. The fields change and the proposal no longer waits; its undo puts both back.
class Configurations::ProfileProposalApplicationsController < Configurations::BaseController
  include RefusedOnPage

  command "settings.profile_apply", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def create
    @profile = Profile.order(:id).first!.apply_proposal

    respond_to do |format|
      format.html { redirect_to back_to(settings_profile_path), status: :see_other, notice: t("configurations.profile_proposal_applications.create.done") }
      format.json { render "configurations/profile_proposals/show", layout: "command", locals: { summary: t("configurations.profile_proposal_applications.create.done") } }
    end
  end
end
