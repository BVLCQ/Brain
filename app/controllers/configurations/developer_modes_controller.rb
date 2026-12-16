# Developer mode (N-06, spec/11 §8), on Configurações › Extensões: off by default, turned on only with the owner's typed
# "ok", and turned off by anyone present. Native local extensions, which it lets run, come with P8-06.
class Configurations::DeveloperModesController < Configurations::BaseController
  def create
    Preference.current.turn_on_developer_mode(typed: params[:typed])
    respond_with_summary t("configurations.developer_modes.create.turned_on")
  rescue Brain::Error => refusal
    respond_with_refusal refusal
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

    def respond_with_refusal(refusal)
      respond_to do |format|
        format.html { redirect_to settings_extensions_path(anchor: "developer-mode"), status: :see_other, alert: refusal.message }
        format.json { render json: { ok: false, error: refusal.to_h }, status: refusal.status }
      end
    end
end
