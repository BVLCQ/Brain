# Developer mode (N-06, spec/11 §8), on Configurações › Extensões: off by default, turned on only through the typed
# consent gate (P3-04: the owner types "ok" in its dialog; an agent relaying him quotes his "ok"), and turned off by
# anyone present. Native local extensions, which it lets run, come with P8-06.
class Configurations::DeveloperModesController < Configurations::BaseController
  command "settings.developer_mode_on", on: :create, kind: :owner_act, gate: :typed_consent, inverse: "settings.developer_mode_off",
    ui: true, example: {}
  command "settings.developer_mode_off", on: :destroy, kind: :fact, irreversible: true, ui: true, example: {}

  def create
    Preference.current.turn_on_developer_mode(typed: params.dig(:gate, :typed))
    respond_with_summary t("configurations.developer_modes.create.turned_on")
  end

  def destroy
    Preference.current.turn_off_developer_mode
    respond_with_summary t("configurations.developer_modes.destroy.turned_off")
  end

  private
    def respond_with_summary(summary)
      respond_to do |format|
        format.html { redirect_to settings_extensions_path(anchor: "developer-mode"), status: :see_other, notice: summary }
        format.json { render json: { ok: true, data: { developer_mode: Preference.current.developer_mode }, summary: } }
      end
    end

    # What the gate's dialog shows of it: what turning it on lets run.
    def gate_preview
      [ t("configurations.developer_modes.gate.preview") ]
    end
end
