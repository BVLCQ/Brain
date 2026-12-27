# Developer mode (N-06, spec/11 §8), Configurações › Extensões › Modo desenvolvedor (the owner's pick D of `ext-dev`): the
# switch, off by default, turned on only through the typed consent gate (P3-04: the owner types "ok" in its dialog; an
# agent relaying him quotes his "ok") and turned off by anyone present, which takes every native local extension off with
# it; and the native extensions `<data>/extensions-dev/` holds, each with its switch.
class Configurations::DeveloperModesController < Configurations::BaseController
  command "settings.developer_mode_on", on: :create, kind: :owner_act, gate: :typed_consent, inverse: "settings.developer_mode_off",
    ui: true, example: {}
  command "settings.developer_mode_off", on: :destroy, kind: :fact, owner_word: "closes, the safe side (ADR-0003): only he turns it on", irreversible: true, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  def show
    @developer_mode = Preference.current.developer_mode
    @natives = Extension::Natives.list
    @running = Extension::Natives.running

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: { developer_mode: @developer_mode, natives: @natives.map(&:to_h), running: @running } } }
    end
  end

  def create
    # The gate's answer as Gateable read it: the owner's session's alone, so a token's `gate` never reaches the model.
    Preference.current.turn_on_developer_mode(typed: gate_answer[:typed])
    respond_with_summary t("configurations.developer_modes.create.turned_on")
  end

  def destroy
    Preference.current.turn_off_developer_mode(**provenance)
    respond_with_summary t("configurations.developer_modes.destroy.turned_off")
  end

  private
    # The owner's page never states a provenance (a browser cannot assert it); an agent's comes with its call.
    def provenance
      Current.presence == "owner" ? {} : params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end

    def respond_with_summary(summary)
      respond_to do |format|
        format.html { redirect_to settings_developer_mode_path, status: :see_other, notice: summary }
        format.json { render json: { ok: true, data: { developer_mode: Preference.current.developer_mode }, summary: } }
      end
    end

    # What the gate's dialog shows of it: what turning it on lets run.
    def gate_preview
      [ Gate::Line.say("configurations.developer_modes.gate.preview") ]
    end
end
