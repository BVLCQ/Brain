# "Procurar atualização": looks at the release feed now, as the daily check and the icon do. It only looks, so anybody may ask;
# starting an update is his alone, on Atualização (B-16).
class Configurations::UpdateChecksController < Configurations::BaseController
  include RefusedOnPage

  command "settings.update_check", on: :create, kind: :fact, owner_word: "only looks: it installs nothing and changes no choice of his", irreversible: true, ui: true,
    params: {}, example: {}

  def create
    found = Update::Check.run
    raise Brain::Error::Validation, t("configurations.update.notices.#{Update.state.error}") if Update.state.error

    summary = found ? t("configurations.update.notices.found", version: found["version"]) : t("configurations.update.notices.current", version: Update.installed_version)

    respond_to do |format|
      format.html { redirect_to settings_update_path, notice: summary }
      format.json { render json: { ok: true, data: { installed: Update.installed_version, available: found&.fetch("version") }, summary: } }
    end
  end

  private
    def refuse_on_page(error)
      request.format.html? ? redirect_to(settings_update_path, alert: error.message) : super
    end
end
