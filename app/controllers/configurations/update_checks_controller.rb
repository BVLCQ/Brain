# "Procurar atualização": looks at the release feed now, as the daily check and the icon do. It only looks, so anybody may ask;
# starting an update is his alone, on Atualização (B-16).
class Configurations::UpdateChecksController < Configurations::BaseController
  include RefusedOnPage

  command "settings.update_check", on: :create, kind: :fact, owner_word: "only looks: it installs nothing and changes no choice of his", irreversible: true, ui: true,
    params: {}, example: {}

  def create
    fresh = Update::Check.run_unless_fresh
    raise Brain::Error::Validation, worded(Update.state.error, fresh) if Update.state.error

    found = Update.state.available
    summary = found ? worded("found", fresh, version: found["version"]) : worded("current", fresh, version: Update.installed_version)

    respond_to do |format|
      format.html { redirect_to settings_update_path, notice: summary }
      format.json { render json: { ok: true, data: { installed: Update.installed_version, available: found&.fetch("version") }, summary: } }
    end
  end

  private
    # What the look came to, said to be the last one's when nothing was asked now.
    def worded(key, fresh, **)
      words = t("configurations.update.notices.#{key}", **)
      fresh ? t("configurations.update.notices.fresh", words:) : words
    end

    def refuse_on_page(error)
      request.format.html? ? redirect_to(settings_update_path, alert: error.message) : super
    end
end
