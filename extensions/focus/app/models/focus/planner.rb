module Focus
  # The focus week, worked out by the model and by nobody else (spec/06 §3, Brain 2's focus.plan): each task in the order of
  # its due date, in the first free stretches of the owner's shifts, around what is busy, until its effort fits or its due date
  # ends. It reads nothing and writes nothing: the same input is the same plan.
  #
  # Brain 2's numbers: seven days from now, blocks of 30 minutes to 2 hours, at most 3 hours of focus a day, and 10 minutes
  # free around what is busy and between two blocks, whichever shift each is in. A block starts and ends on a quarter of an
  # hour, as the page draws them.
  class Planner
    DAYS = 7
    SHORTEST = 30
    LONGEST = 120
    A_DAY = 180
    MARGIN = 10.minutes
    QUARTER = 15

    # What found no room: the task, the minutes that are missing, and why (`no_room` before its due date, or `later`: the due
    # date is past these days, so the next plan takes it).
    Missing = Data.define(:task, :minutes, :reason)
    Result = Data.define(:blocks, :missing)

    def self.days(now) = (now.to_date...(now.to_date + DAYS)).to_a

    # `tasks` have a code, a due date and minutes; `busy` is pairs of moments, and so is `done`, today's focus that is behind him: it
    # counts in the day's 3 hours and keeps its 10 minutes.
    def initialize(tasks:, hours:, busy:, now:, done: [])
      @tasks, @hours, @taken, @now = tasks, hours, busy + done, now
      @a_day = Hash.new(0)
      done.each { |from, to| @a_day[from.in_time_zone(hours.zone).to_date] += ((to - from) / 60).ceil }
    end

    def call
      placed = []
      missing = @tasks.sort_by { [ it.due_on, it.code ] }.filter_map do |task|
        need = up(task.effort_minutes)
        while need.positive? && (from, minutes = place(need, before: deadline(task)))
          placed << [ task.code, from, from + minutes.minutes ]
          need -= minutes
        end
        Missing.new(task: task.code, minutes: need, reason: task.due_on > @hours.days.last ? "later" : "no_room") if need.positive?
      end
      blocks = placed.sort_by { |_, from, _| from }.map.with_index(1) { |(task, from, to), number| Block.new(number:, task:, starts_at: from, ends_at: to) }

      Result.new(blocks:, missing:)
    end

    private
      # The end of its due date. One that is late already takes the first room there is.
      def deadline(task)
        @hours.at(task.due_on < @now.to_date ? @hours.days.last : task.due_on, "24:00")
      end

      # Takes the first room for these minutes, or for a part of them: where it starts and how long it is.
      def place(need, before:)
        free.each do |day, from, to|
          starts = quarter_after(from)
          room = [ ([ to, before ].min - starts) / 60, A_DAY - @a_day[day] ].min.to_i / QUARTER * QUARTER
          next unless (minutes = part_of(need, room))

          @a_day[day] += minutes
          @free = without(free, starts, starts + minutes.minutes)
          return [ starts, minutes ]
        end
        nil
      end

      # A block is never shorter than half an hour, so it leaves no rest that would be, when it can.
      def part_of(need, room)
        return if room < SHORTEST

        minutes = need.clamp(SHORTEST, [ room, LONGEST ].min)
        rest = need - minutes
        rest.between?(1, SHORTEST - 1) && minutes - (SHORTEST - rest) >= SHORTEST ? minutes - (SHORTEST - rest) : minutes
      end

      # What is left of the shifts, in order: [ day, from, to ].
      def free
        @free ||= @taken.inject(@hours.stretches.map { [ it.day, [ it.starts_at, @now ].max, it.ends_at ] }) { |spans, (from, to)| without(spans, from, to) }
      end

      # The spans without what is taken and the 10 minutes on each side of it: each is left in none, one or two pieces.
      def without(spans, taken_from, taken_to)
        spans.flat_map do |day, from, to|
          [ [ day, from, [ to, taken_from - MARGIN ].min ], [ day, [ from, taken_to + MARGIN ].max, to ] ].select { |_, start, finish| start < finish }
        end
      end

      def up(minutes) = (minutes / QUARTER.to_f).ceil * QUARTER

      def quarter_after(time)
        past = (time.min * 60 + time.sec + time.subsec) % (QUARTER * 60)
        past.zero? ? time : time + (QUARTER * 60 - past)
      end
  end
end
