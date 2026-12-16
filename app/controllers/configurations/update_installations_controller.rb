# "Atualizar agora": the owner starts the update the last check found (Update::Apply). The steps appear on Atualização as
# they resolve; leaving the page does not stop them.
class Configurations::UpdateInstallationsController < Configurations::BaseController
  def create
    Update::Apply.new.save
    redirect_to settings_update_path
  rescue Brain::Error => error
    redirect_to settings_update_path, alert: error.message
  end
end
