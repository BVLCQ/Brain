# "Sincronizar agora" on Rotina (P4-11a; spec/07 §5): starts a round of the Auto-sync as a live job, which Rotina's card
# follows. The owner's, in person or relayed with his words (`settings.auto_sync_run`); an agent alone is sent to his gate
# and the routine itself is refused, as the kind of the command says. Its undo is the job's cancel.
class Configurations::AutoSyncRoundsController < Configurations::BaseController
  include RefusedOnPage

  command "settings.auto_sync_run", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}

  def create
    @run = AutoSync.start_now

    respond_to do |format|
      notice = t("configurations.auto_sync_rounds.create.round_started")

      format.html { redirect_to settings_routine_path, status: :see_other, notice: }
      format.json { render :create, layout: "command", status: :created, locals: { summary: notice } }
    end
  end
end
