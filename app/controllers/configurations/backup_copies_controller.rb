# "Fazer backup agora" (spec/06 §6): starts a copy into the owner's folder as a live job, which the page's card follows. The
# owner's, in person or relayed with his words (`doors.backup`); an agent alone is sent to his gate and an unattended run is
# refused, as the kind of the command says. It takes no parameter: nobody names a path. Its undo is the job's cancel.
class Configurations::BackupCopiesController < Configurations::BaseController
  include RefusedOnPage

  command "doors.backup", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", params: {}, example: {}

  def create
    @run = Backup.start_now

    respond_to do |format|
      notice = t("configurations.backup_copies.create.started")

      format.html { redirect_to settings_backup_path, status: :see_other, notice: }
      format.json { render :create, layout: "command", status: :created, locals: { summary: notice } }
    end
  end
end
