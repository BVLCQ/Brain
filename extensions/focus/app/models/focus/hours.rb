module Focus
  # The owner's shifts laid on the plan's days, as moments, a day at a time (B-14): a shift that runs past midnight is its
  # evening on its own day and its small hours on the next one, so a block is always inside one day. The clock's changes are
  # the zone's: a shift from 01:00 to 04:00 on the night the clock jumps from 02:00 to 03:00 is two hours long.
  class Hours
    # A day of the plan, and a stretch of a shift on it.
    Stretch = Data.define(:day, :starts_at, :ends_at)

    attr_reader :zone, :days

    def initialize(shifts:, days:, zone:)
      @shifts, @days, @zone = shifts, days, zone
    end

    def stretches
      @stretches ||= days.flat_map { |day| of(day) }
    end

    # The moment a clock shows `time` on that day; "24:00" is the midnight that ends it.
    def at(day, time)
      hour, minute = time.split(":").map(&:to_i)
      hour == 24 ? zone.local(*(day + 1).then { [ it.year, it.month, it.day ] }) : zone.local(day.year, day.month, day.day, hour, minute)
    end

    # Whether he works all the time between the two moments.
    def cover?(from, to)
      stretches.sort_by(&:starts_at).each do |stretch|
        from = stretch.ends_at if stretch.starts_at <= from && stretch.ends_at > from
      end
      from >= to
    end

    private
      def of(day)
        yesterdays = @shifts.select { it.overnight? && it.weekday == (day - 1).cwday }.map { [ "00:00", it.end_time ] }
        todays = @shifts.select { it.weekday == day.cwday }.map { [ it.start_time, it.overnight? ? "24:00" : it.end_time ] }

        (yesterdays + todays).map { |from, to| Stretch.new(day:, starts_at: at(day, from), ends_at: at(day, to)) }
          .select { it.starts_at < it.ends_at }.sort_by(&:starts_at)
      end
  end
end
