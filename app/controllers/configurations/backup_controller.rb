# Backup (spec/06 §6; the owner's pick B of `cfg-backup`, "Último backup em destaque"): how he stands, where and when the
# copies are made, and the copies. The folder and the schedule are his in person alone (Brain 2's #235, ADR-0025): no
# command, so no agent has a way to name a folder, and the model refuses every other voice too.
class Configurations::BackupController < Configurations::BaseController
  include BackupPage

  # Its JSON is what the page asks while a restore runs, through the restart: whether a step moved on.
  def show
    respond_to do |format|
      format.html { load_backup }
      format.json { render json: { ok: true, data: { signature: helpers.restore_signature(Backup::Restore::Told.new) } } }
    end
  end

  # A folder that cannot take the copies is said beside its field, with what he typed still there.
  def update
    Preference.current.change_backup(**typed)
    redirect_to settings_backup_path, status: :see_other, notice: t("configurations.backup.update.done")
  rescue Backup::Refused => refused
    @refusal, @typed = refused.message, typed
    load_backup
    render :show, status: :unprocessable_entity
  end

  private
    def typed
      params.require(:backup).permit(:folder, :weekday, :time, :keep).to_h.symbolize_keys.reverse_merge(folder: "", weekday: "", time: "", keep: "")
    end
end
