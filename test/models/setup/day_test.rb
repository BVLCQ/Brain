require "test_helper"

# The day A máquina draws (Setup::Day): his first working day, its shifts, and when the Auto-sync runs in it.
class Setup::DayTest < ActiveSupport::TestCase
  THURSDAY = Date.new(2026, 12, 24)

  test "draws the first working day of the week, with a night's end and the time before the first shift" do
    day = day([ [ 7, "22:00", "02:00" ], [ 2, "04:00", "12:00" ], [ 2, "13:00", "18:00" ], [ 1, "20:00", "03:00" ] ])
    assert_equal [ 1, [ [ 0, 120 ], [ 1200, 1440 ] ], %w[ 19:40 ] ], [ day.weekday, day.stretches, day.times ]
  end

  test "draws his own times in order, on or off, and Monday while he has no shift" do
    empty = day([])
    assert_equal [ 1, [], [], [] ], [ empty.weekday, empty.stretches, empty.times, empty.marks ]
    assert_not empty.on?

    timed = day([], times: %w[ 07:40 18:00 ], enabled: true)
    assert_equal [ true, %w[ 07:40 18:00 ] ], [ timed.on?, timed.times ]
  end

  # What the page draws, in px (setup_machine_test measures them): the line on a 390 px phone and on a 1440 px desktop, and
  # the room a written time takes, its padding included.
  LINES = { phone: 306, desktop: 814 }.freeze
  LABEL = 40.4

  test "writes no time over another nor outside the line, for every pair of times, on a phone and on a desktop" do
    schedule = AutoSync::Schedule.new(AutoSync::Settings.new("enabled" => true, "catch_up" => false, "times" => []), [])
    every = (0...Shift::DAY).step(10).to_a.push(Shift::DAY - 1).map { format("%02d:%02d", *it.divmod(60)) }

    LINES.each do |name, width|
      every.combination(2) do |pair|
        written = marks_of(schedule, pair).select(&:named).map { |mark| drawn(mark, width) }
        assert written.all? { |from, to| from >= 0 && to <= width }, "#{name}: #{pair} leaves the line"
        assert written.each_cons(2).all? { |one, other| one.last <= other.first }, "#{name}: #{pair} overlap"
      end
    end
  end

  test "keeps every mark, writes the first of two times too close together, and writes a late one before its mark" do
    { %w[ 18:00 22:00 ] => %w[ 18:00 ], %w[ 19:00 22:00 ] => %w[ 19:00 ], %w[ 19:30 22:00 ] => %w[ 19:30 ], %w[ 21:30 ] => %w[ 21:30 ],
      %w[ 07:40 12:00 19:00 22:00 ] => %w[ 07:40 12:00 19:00 ], %w[ 07:40 13:00 22:00 ] => %w[ 07:40 13:00 22:00 ] }.each do |times, named|
      marks = day([], times:).marks
      assert_equal [ times, named ], [ marks.map(&:time), marks.select(&:named).map(&:time) ]
    end
    assert_equal %w[ 21:30 23:59 ], day([], times: %w[ 00:00 13:00 21:30 23:59 ]).marks.select(&:before?).map(&:time)
  end

  private
    def marks_of(schedule, times)
      Setup::Day.new(schedule, [], today: THURSDAY).tap { |day| day.define_singleton_method(:times) { times } }.marks
    end

    # Where the page writes it: at its mark, to the right, or to the left (`before?`).
    def drawn(mark, width)
      at = mark.minute * width / Shift::DAY.to_f
      mark.before? ? [ at - LABEL, at ] : [ at, at + LABEL ]
    end

    def day(shifts, times: [], enabled: false)
      shifts = shifts.map { |weekday, start_time, end_time| Shift.new(weekday:, start_time:, end_time:) }
      settings = AutoSync::Settings.new("enabled" => enabled, "catch_up" => false, "times" => times)
      Setup::Day.new(AutoSync::Schedule.new(settings, shifts), shifts, today: THURSDAY)
    end
end
