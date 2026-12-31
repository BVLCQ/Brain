# The keys of one letter (WCAG 2.1.4, P10-02c): Atalhos' switch turns off every key of a single character, for each browser the owner
# opens Brain in. His, in person or relayed with his words.
class Configurations::LetterKeysController < Configurations::BaseController
  include RefusedOnPage

  command "settings.letter_keys_set", on: :update, kind: :owner_act, ui: true, inverse: "events.undo",
    params: { enabled: { type: :boolean, required: true } }, example: { enabled: false }

  def update
    preference = Preference.current
    before = preference.letter_keys?
    preference.set_letter_keys(@checked_params.fetch("enabled"))
    summary = summary_of(before, preference.letter_keys?)

    respond_to do |format|
      format.html { redirect_to settings_number_keys_path, status: :see_other, notice: summary }
      format.json { render json: { ok: true, data: { letter_keys: preference.letter_keys? }, summary: } }
    end
  end

  private
    def summary_of(before, after)
      return t("configurations.letter_keys.update.unchanged") if after == before

      after ? t("configurations.letter_keys.update.turned_on") : t("configurations.letter_keys.update.turned_off")
    end
end
