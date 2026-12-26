# Auto-sync's switches on Rotina (P4-11a; spec/07 §5, the owner's pick B of `cfg-rotina`): the routine on or off, and its
# catch-up after sleep. The owner's, in person or relayed with his words (`settings.auto_sync_update`); an agent alone is
# sent to his gate and the routine itself is refused, as the kind of the command says.
class Configurations::AutoSyncController < Configurations::BaseController
  include RefusedOnPage

  command "settings.auto_sync_update", on: :update, kind: :owner_act, ui: true, inverse: "events.undo", scope: :auto_sync,
    params: { enabled: { type: :boolean }, catch_up: { type: :boolean } },
    example: { enabled: true }

  def update
    preference = Preference.current
    before = AutoSync::Settings.new(preference.auto_sync)
    enabled, catch_up = @checked_params.values_at("enabled", "catch_up")

    preference.change_auto_sync(enabled:, catch_up:)
    @settings = AutoSync::Settings.new(preference.reload.auto_sync)
    summary = t(summary_key(before, enabled))

    respond_to do |format|
      format.html { redirect_to back_to(settings_routine_path), status: :see_other, notice: summary }
      format.json { render :show, layout: "command", locals: { summary: } }
    end
  end

  private
    # The words of what happened, each named whole (the locales test reads them): nothing, the catch-up alone, the switch.
    def summary_key(before, enabled)
      return "configurations.auto_sync.unchanged" if @settings.state == before.state
      return @settings.catch_up? ? "configurations.auto_sync.catch_up_on" : "configurations.auto_sync.catch_up_off" if enabled.nil?

      @settings.enabled? ? "configurations.auto_sync.enabled_on" : "configurations.auto_sync.enabled_off"
    end
end
