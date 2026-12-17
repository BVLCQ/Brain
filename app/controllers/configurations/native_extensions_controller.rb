# A native local extension's switch, on Modo desenvolvedor (N-06, spec/11 §8). Turning one on (or trying again after it
# failed) checks it in a throwaway process first and loads it as Brain starts again; turning one off takes its pages and
# commands out at once, and its code as Brain starts again. Extension::Natives says who may do which.
class Configurations::NativeExtensionsController < Configurations::BaseController
  def create
    extension = Extension::Natives.turn_on(params.require(:name))
    respond_with_summary t("configurations.native_extensions.create.turned_on", title: extension.name)
  rescue Brain::Error => refusal
    respond_with_refusal refusal
  end

  def destroy
    extension = Extension::Natives.turn_off(params[:name])
    respond_with_summary t("configurations.native_extensions.destroy.turned_off", title: extension.name)
  rescue ActiveRecord::RecordNotFound
    respond_with_refusal Brain::Extensions::Refused.new(:native_missing, field: "name", extension: params[:name].to_s)
  end

  private
    def respond_with_summary(summary)
      respond_to do |format|
        format.html { redirect_to settings_developer_mode_path(anchor: "natives"), status: :see_other, notice: summary }
        format.json { render json: { ok: true, data: { natives: Extension::Natives.list.map(&:to_h) }, summary: } }
      end
    end

    def respond_with_refusal(refusal)
      respond_to do |format|
        format.html { redirect_to settings_developer_mode_path(anchor: "natives"), status: :see_other, alert: refusal.message }
        format.json { render json: { ok: false, error: refusal.to_h }, status: refusal.status }
      end
    end
end
