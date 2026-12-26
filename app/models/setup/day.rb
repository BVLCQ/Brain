# The day A máquina draws: his first working day of the week, with its shifts and the times the Auto-sync runs, or would
# once it is on.
class Setup::Day
  # The minutes of the line kept for a written time: on a phone, 390 px wide, it takes 40 px of about 306 (190 minutes, which
  # setup_machine_test measures), and a little more in another system's font. A time with no room of its own has its mark.
  LABEL_ROOM = 200

  Mark = Data.define(:time, :minute, :named) do
    # Near midnight the time is written before its mark, inside the line.
    def before? = minute + LABEL_ROOM > Shift::DAY

    # The minutes it is written over.
    def span = before? ? (minute - LABEL_ROOM..minute) : (minute..minute + LABEL_ROOM)
  end

  attr_reader :weekday

  # `shifts` is the week's (Shift.ordered), materialised by the caller.
  def initialize(schedule, shifts, today:)
    @schedule, @shifts, @today = schedule, shifts, today
    @weekday = shifts.map(&:weekday).min || 1
  end

  def on? = @schedule.settings.enabled?

  # [ from, to ] in minutes, the end of the night before's shift included.
  def stretches
    @stretches ||= @shifts.flat_map(&:stretches).filter_map { |day, from, to| [ from, to ] if day == weekday }.sort
  end

  def times
    @times ||= @schedule.times_on(@today + (weekday - @today.cwday) % 7).sort
  end

  def marks
    written = 0
    times.map do |time|
      mark = Mark.new(time:, minute: @schedule.minutes_of(time), named: true)
      next mark.with(named: false) if mark.span.begin < written

      written = mark.span.end
      mark
    end
  end
end
