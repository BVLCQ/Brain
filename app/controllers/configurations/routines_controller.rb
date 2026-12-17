# Rotina (B-14; the owner's pick B of `cfg-rotina`, "O seu dia numa linha"): each weekday's shifts on a line of the 24
# hours, then the shifts with the form that adds one, in the machine's time zone. Auto-sync's part of the pick is its
# own task's.
class Configurations::RoutinesController < Configurations::BaseController
  def show
    @shifts = Shift.ordered.to_a
    @zone = Current.zone
    @day_lines = Shift::WEEKDAYS.to_h { |weekday| [ weekday, covered(weekday) ] }
  end

  private
    # The half hours of the day a shift covers: the day's own shifts, and the hours after midnight of the night before's.
    def covered(weekday)
      before = weekday == 1 ? 7 : weekday - 1
      own = @shifts.select { it.weekday == weekday }.flat_map(&:half_hours)
      carried = @shifts.select { it.weekday == before }.flat_map { it.half_hours(after_midnight: true) }
      (own + carried).to_set
    end
end
