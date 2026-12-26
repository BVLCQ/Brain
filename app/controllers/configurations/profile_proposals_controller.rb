# The change an agent proposes to the profile (C-10): the agent proposes it with where it read it, and it waits on
# Perfil › Você; the owner discards it there (x), or applies it (Configurations::ProfileProposalApplicationsController).
class Configurations::ProfileProposalsController < Configurations::BaseController
  include RefusedOnPage

  command "settings.profile_propose", on: :create, kind: :fact, owner_word: :guarded, scope: :proposal, ui: false,
    irreversible: true, params: Configurations::ProfilesController::FIELDS.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { role: "sócio-padeiro e responsável pela expansão", source: "SRC-0001" }
  command "settings.profile_discard", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def create
    given = params.fetch(:proposal, {}).permit(*Profile::FIELDS, :prov, :source).to_h.symbolize_keys
    @profile = Profile.current.propose(**given.slice(*Profile::FIELDS.map(&:to_sym)), prov: given[:prov], source: given[:source])

    respond_to do |format|
      format.html { redirect_to settings_profile_path, status: :see_other, notice: t("configurations.profile_proposals.create.done") }
      format.json { render :show, layout: "command", status: :created, locals: { summary: t("configurations.profile_proposals.create.done") } }
    end
  end

  def destroy
    @profile = Profile.order(:id).first!.discard_proposal

    respond_to do |format|
      format.html { redirect_to back_to(settings_profile_path), status: :see_other, notice: t("configurations.profile_proposals.destroy.done") }
      format.json { render :show, layout: "command", locals: { summary: t("configurations.profile_proposals.destroy.done") } }
    end
  end
end
