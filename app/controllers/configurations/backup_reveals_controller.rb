# "Mostrar na pasta" on a copy (O-08): shown in its folder by the system's file manager. The copy is found by its name among
# those in the owner's folder, so no name leads anywhere else.
class Configurations::BackupRevealsController < Configurations::BaseController
  def create
    copy = Backup::Shelf.new.find(params[:name].to_s) or raise Brain::Error::Validation.new(t("backups.reveal.gone"), field: "name")
    copy.reveal

    redirect_to settings_backup_path, status: :see_other, notice: t("backups.reveal.shown")
  rescue Brain::Error::Validation => refusal
    redirect_to settings_backup_path, status: :see_other, alert: refusal.message
  end
end
