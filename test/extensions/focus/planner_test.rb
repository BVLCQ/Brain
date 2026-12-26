require "test_helper"

# The focus schedule (spec/06 §3, B-14, Brain 2's focus.plan): the model's alone, from tasks, shifts, busy time and the clock.
# It reads and writes nothing, so each rule is a case here.
class Focus::PlannerTest < ActiveSupport::TestCase
  Task = Data.define(:code, :due_on, :effort_minutes)
  Shift = Brain::Extensions::Shifts::Shift
  MONDAY = Date.new(2026, 12, 14)

  test "takes the nearest due date first, in the first room of the shifts, with ten minutes between two blocks" do
    result = plan([ task(1, "2026-12-18", 60), task(2, "2026-12-15", 90), task(3, "2026-12-18", 30) ], shifts: [ shift(1, "04:00", "11:00") ])

    assert_equal [ "TASK-2 seg 04:00–05:30", "TASK-1 seg 05:45–06:45", "TASK-3 seg 07:00–07:30" ], lines(result)
    assert_equal [ 1, 2, 3 ], result.blocks.map(&:number)
    assert_empty result.missing
  end

  test "goes around what is busy, with ten minutes free on each side" do
    result = plan([ task(1, "2026-12-14", 120) ], shifts: [ shift(1, "09:00", "13:00") ], busy: [ [ "10:00", "11:00" ] ])

    assert_equal [ "TASK-1 seg 09:00–09:45", "TASK-1 seg 11:15–12:30" ], lines(result)
  end

  test "cuts a long task in blocks of two hours at most, stops at three hours a day, and leaves no rest under half an hour" do
    result = plan([ task(1, "2026-12-15", 320) ], shifts: [ shift(1, "08:00", "18:00"), shift(2, "08:00", "18:00") ])
    assert_equal [ "TASK-1 seg 08:00–10:00", "TASK-1 seg 10:15–11:15", "TASK-1 ter 08:00–10:00", "TASK-1 ter 10:15–10:45" ], lines(result)

    assert_equal [ 105, 30 ], plan([ task(1, "2026-12-15", 130) ], shifts: [ shift(1, "08:00", "18:00") ]).blocks.map(&:minutes)
  end

  test "gives a small task half an hour, and rounds an effort up to a quarter of an hour" do
    result = plan([ task(1, "2026-12-14", 5), task(2, "2026-12-15", 50) ], shifts: [ shift(1, "08:00", "18:00") ])

    assert_equal [ 30, 60 ], result.blocks.map(&:minutes)
  end

  test "says what does not fit before its due date, and what is due after these days" do
    result = plan([ task(1, "2026-12-14", 240), task(2, "2027-01-20", 600) ], shifts: [ shift(1, "08:00", "09:00"), shift(3, "08:00", "09:00") ])

    assert_equal [ "TASK-1 seg 08:00–09:00", "TASK-2 qua 08:00–09:00" ], lines(result)
    assert_equal [ [ "TASK-1", 180, "no_room" ], [ "TASK-2", 540, "later" ] ], result.missing.map { [ it.task, it.minutes, it.reason ] }
  end

  test "places a late task in the first room there is" do
    assert_equal [ "TASK-1 qua 08:00–09:00" ], lines(plan([ task(1, "2026-12-01", 60) ], shifts: [ shift(3, "08:00", "12:00") ]))
  end

  test "never plans in the past: a day under way starts at the next quarter of an hour" do
    result = plan([ task(1, "2026-12-14", 60) ], shifts: [ shift(1, "08:00", "18:00") ], at: "09:07:30")

    assert_equal [ "TASK-1 seg 09:15–10:15" ], lines(result)
  end

  test "works the evening of a night shift on its day and the small hours on the next one, yesterday's shift included" do
    shifts = [ shift(7, "22:00", "02:00"), shift(1, "22:00", "02:00") ]
    result = plan([ task(1, "2026-12-15", 300) ], shifts:)

    assert_equal [ "TASK-1 seg 00:00–02:00", "TASK-1 seg 22:00–23:00", "TASK-1 ter 00:00–02:00" ], lines(result)
  end

  test "keeps the ten minutes across midnight and between two shifts that touch" do
    night = plan([ task(1, "2026-12-15", 240) ], shifts: [ shift(1, "22:00", "06:00") ])
    assert_equal [ "TASK-1 seg 22:00–00:00", "TASK-1 ter 00:15–02:15" ], lines(night)

    touching = plan([ task(1, "2026-12-14", 180) ], shifts: [ shift(1, "08:00", "10:00"), shift(1, "10:00", "12:00") ])
    assert_equal [ "TASK-1 seg 08:00–10:00", "TASK-1 seg 10:15–11:15" ], lines(touching)
  end

  test "counts today's focus that is behind him in the day's three hours, with its ten minutes, and in no other day" do
    shifts = [ shift(1, "08:00", "18:00"), shift(2, "08:00", "18:00") ]
    result = plan([ task(1, "2026-12-15", 180) ], shifts:, at: "12:00", done: [ [ "08:00", "10:00" ], [ "11:30", "12:00" ] ])

    assert_equal [ "TASK-1 seg 12:15–12:45", "TASK-1 ter 08:00–10:00", "TASK-1 ter 10:15–10:45" ], lines(result)
  end

  test "has nothing to place in with no shift" do
    result = plan([ task(1, "2026-12-15", 60) ], shifts: [])

    assert_empty result.blocks
    assert_equal [ 60 ], result.missing.map(&:minutes)
  end

  test "keeps a shift's hours true on the nights the clock changes" do
    zone = ActiveSupport::TimeZone["America/New_York"]
    night = [ shift(7, "01:00", "04:00") ]

    spring = plan([ task(1, "2026-03-08", 180) ], shifts: night, day: Date.new(2026, 3, 8), zone:)
    assert_equal [ "TASK-1 dom 01:00–04:00" ], lines(spring, zone), "from 01:00 to 04:00 that night are two hours"
    assert_equal [ 120 ], spring.blocks.map(&:minutes)
    assert_equal [ 60 ], spring.missing.map(&:minutes)

    autumn = plan([ task(1, "2026-11-01", 240) ], shifts: night, day: Date.new(2026, 11, 1), zone:)
    assert_equal 180, autumn.blocks.sum(&:minutes)
    assert_equal zone.local(2026, 11, 2), Focus::Hours.new(shifts: night, days: [], zone:).at(Date.new(2026, 11, 1), "24:00"), "a day of 25 hours ends at midnight"
    assert_equal 4.hours, Focus::Hours.new(shifts: night, days: [ Date.new(2026, 11, 1) ], zone:).stretches.sole.then { it.ends_at - it.starts_at }
  end

  test "plans the days of the machine's zone, wherever it is" do
    %w[ UTC America/Sao_Paulo Pacific/Kiritimati ].each do |name|
      zone = ActiveSupport::TimeZone[name]
      assert_equal [ "TASK-1 seg 08:00–09:00" ], lines(plan([ task(1, "2026-12-14", 60) ], shifts: [ shift(1, "08:00", "09:00") ], zone:), zone), name
    end
  end

  private
    def zone = ActiveSupport::TimeZone["America/Sao_Paulo"]
    def task(number, due_on, minutes) = Task.new(code: "TASK-#{number}", due_on: Date.iso8601(due_on), effort_minutes: minutes)
    def shift(weekday, start_time, end_time) = Shift.new(weekday:, start_time:, end_time:)

    def plan(tasks, shifts:, busy: [], done: [], at: "00:00", day: MONDAY, zone: self.zone)
      now = zone.parse("#{day} #{at}")
      busy, done = [ busy, done ].map { |pairs| pairs.map { |pair| pair.map { zone.parse("#{day} #{it}") } } }
      Focus::Planner.new(tasks:, hours: Focus::Hours.new(shifts:, days: Focus::Planner.days(now), zone:), busy:, done:, now:).call
    end

    def lines(result, zone = self.zone)
      result.blocks.map do |block|
        from, to = [ block.starts_at, block.ends_at ].map { it.in_time_zone(zone) }
        "#{block.task} #{%w[ dom seg ter qua qui sex sáb ][from.wday]} #{from.strftime("%H:%M")}–#{to.strftime("%H:%M")}"
      end
    end
end
