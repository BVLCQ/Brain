# A shift on Rotina (B-14): added for one day or a run of days (`seg-sex`), and taken away one by one. The routine is
# the owner's: in person, or relayed with his words.
class Configurations::ShiftsController < Configurations::BaseController
  include RefusedOnPage

  command "settings.shift_add", on: :create, kind: :owner_act, scope: :shift, ui: true, inverse: "events.undo",
    params: {
      days: { type: :string, enum: Shift::DAYS.keys, required: true },
      start_time: { type: :string, code: true, required: true, max: 5 },
      end_time: { type: :string, code: true, required: true, max: 5 }
    },
    example: { days: "seg-sex", start_time: "13:00", end_time: "17:00" }
  command "settings.shift_remove", on: :destroy, kind: :owner_act, ui: true, inverse: "events.undo", example: {}

  def create
    given = params.require(:shift)
    @shifts = Shift.add(days: given[:days], start_time: given[:start_time], end_time: given[:end_time])
    respond_with t("configurations.shifts.create.done", count: @shifts.size, start: @shifts.first.start_time, end: @shifts.first.end_time), status: :created
  end

  def destroy
    shift = Shift.find(params[:id])
    shift.remove
    @shifts = [ shift ]
    respond_with t("configurations.shifts.destroy.done", day: t("configurations.routines.show.weekdays")[shift.weekday - 1], start: shift.start_time, end: shift.end_time)
  end

  private
    def respond_with(summary, status: :ok)
      respond_to do |format|
        format.html { redirect_to back_to(settings_routine_path), status: :see_other, notice: summary }
        format.json { render :show, layout: "command", status:, locals: { summary: } }
      end
    end
end
