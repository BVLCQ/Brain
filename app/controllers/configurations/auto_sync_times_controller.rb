# The times the Auto-sync runs on Rotina (P4-11a; spec/07 §5): added one by one, each taken away by the time itself, in the
# body (a path's segment is a record's code). The owner's, in person or relayed with his words (`settings.auto_sync_time_add`,
# `settings.auto_sync_time_remove`); never an agent alone, never the routine itself.
class Configurations::AutoSyncTimesController < Configurations::BaseController
  include RefusedOnPage

  command "settings.auto_sync_time_add", on: :create, kind: :owner_act, ui: true, inverse: "events.undo", scope: :auto_sync_time,
    params: { time: { type: :string, code: true, required: true, max: 5 } },
    example: { time: "07:40" }
  command "settings.auto_sync_time_remove", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", scope: :auto_sync_time,
    params: { time: { type: :string, code: true, required: true, max: 5 } },
    example: { time: "07:40" }

  def create
    @settings = changed { |preference| preference.add_auto_sync_time(@checked_params["time"]) }
    respond_with t("configurations.auto_sync_times.time_added", time: @checked_params["time"]), status: :created
  end

  def destroy
    @settings = changed { |preference| preference.remove_auto_sync_time(@checked_params["time"]) }
    respond_with t("configurations.auto_sync_times.time_removed", time: @checked_params["time"])
  end

  private
    # The settings after the change, read back from the row the change wrote.
    def changed
      preference = Preference.current
      yield preference
      AutoSync::Settings.new(preference.reload.auto_sync)
    end

  private
    def respond_with(summary, status: :ok)
      respond_to do |format|
        format.html { redirect_to back_to(settings_routine_path), status: :see_other, notice: summary }
        format.json { render "configurations/auto_sync/show", layout: "command", status:, locals: { summary: } }
      end
    end
end
