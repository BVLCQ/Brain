# The theme (ui-style.md §2): Aparência › Tema's three cards and the sidebar's switch set it, for every browser the
# owner opens Brain in. `auto` follows the system.
class Configurations::ThemesController < Configurations::BaseController
  include RefusedOnPage

  command "settings.theme_set", on: :update, kind: :owner_act, scope: :appearance, ui: true, inverse: "events.undo",
    params: { theme: { type: :string, enum: Preference::THEMES, required: true } }, example: { theme: "brain-dark" }

  def update
    preference = Preference.current.set_theme(params.require(:appearance)[:theme])
    summary = t("configurations.themes.update.done", theme: t(preference.theme, scope: "configurations.themes.names"))

    respond_to do |format|
      format.html { redirect_back_or_to settings_appearance_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { theme: preference.theme }, summary: } }
    end
  end
end
