# Rotina (B-14; the owner's pick B of `cfg-rotina`, "O seu dia numa linha"): each weekday's shifts on a line of the 24
# hours, with the Auto-sync's times marked on it; then the shifts with the form that adds one, and Auto-sync's card (its
# switches, its times, the next round in words), the last round's card and the rules. Times are the machine's zone.
class Configurations::RoutinesController < Configurations::BaseController
  def show
    @shifts = Shift.ordered.to_a
    @zone = Current.zone
    @today = Current.today
    @day_lines = Shift::WEEKDAYS.to_h { |weekday| [ weekday, covered(weekday) ] }
    @auto_sync = AutoSync::Settings.current
    @schedule = AutoSync::Schedule.new(@auto_sync, @shifts)
    @marks = Shift::WEEKDAYS.to_h { |weekday| [ weekday, @schedule.marks_on(@today + ((weekday - @today.cwday) % 7)) ] }
    @day_marks = @marks.transform_values { |times| times.flat_map { |time| (0...48).select { |slot| @schedule.minutes_of(time).between?(slot * 30, (slot + 1) * 30 - 1) } }.to_set }
    @suggested_time = @schedule.before_earliest_shift
    @next_round = @schedule.next_round(Current.time)
    @last_round = AutoSync.last_round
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
