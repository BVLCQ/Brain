# "Procurar atualização": looks at the release feed now, as the daily check and the icon do. It only looks.
class Configurations::UpdateChecksController < Configurations::BaseController
  def create
    found = Update::Check.run
    error = Update.state.error

    if error
      redirect_to settings_update_path, alert: t("configurations.update.notices.#{error}")
    elsif found
      redirect_to settings_update_path, notice: t("configurations.update.notices.found", version: found["version"])
    else
      redirect_to settings_update_path, notice: t("configurations.update.notices.current", version: Update.installed_version)
    end
  end
end
