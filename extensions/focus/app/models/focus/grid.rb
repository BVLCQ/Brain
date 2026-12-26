module Focus
  # The week as the page draws it: a column a day and a row a quarter of an hour, only the hours he works or that have a block,
  # so a dawn and a night shift do not stand a day apart. An item says its column and the rows it takes, on the clock of the
  # wall, in minutes from the day's midnight.
  class Grid
    Item = Data.define(:column, :top, :bottom, :from, :to, :subject)
    # The rows of the days' names, above the hours.
    HEAD = 1

    attr_reader :days, :hours

    def initialize(days:, zone:, stretches:, busy:, blocks:)
      @days, @zone = days, zone
      @spans = { shifts: spans(stretches), blocks: spans(blocks), busy: spans(busy) }
      @hours = (@spans[:shifts] + @spans[:blocks]).flat_map { |_, _, from, to| (from / 60..(to - 1) / 60).to_a }.uniq.sort
    end

    def rows = hours.size * 4
    def shifts = items(:shifts)
    def blocks = items(:blocks)
    def busy = items(:busy)

    def row_of(hour) = hours.index(hour) * 4 + HEAD + 1

    # Whether the hour before this one is not drawn: the page leaves a gap there.
    def gap_before?(hour) = hour != hours.first && !hours.include?(hour - 1)

    private
      # [ subject, day, from, to ]: a thing that lasts days is once in each.
      def spans(things)
        things.flat_map do |thing|
          from, to = thing.starts_at.in_time_zone(@zone), thing.ends_at.in_time_zone(@zone)
          days.filter_map do |day|
            next if day < from.to_date || day > to.to_date || (to.to_date == day && to == to.beginning_of_day)

            [ thing, day, from.to_date == day ? minute(from) : 0, to.to_date == day ? minute(to) : 1440 ]
          end
        end
      end

      def items(kind)
        @spans[kind].map { |subject, day, from, to| Item.new(column: days.index(day) + 2, top: row(from, :floor), bottom: row(to, :ceil), from:, to:, subject:) }.select { it.top < it.bottom }
      end

      # The row a minute of the day falls on; one in an hour that is not drawn falls on the edge of the next one that is.
      def row(minute, rounding)
        hour = minute / 60
        quarter = hours.include?(hour) ? (minute % 60 / 15.0).public_send(rounding) : 0
        hours.count { it < hour } * 4 + quarter + HEAD + 1
      end

      def minute(time) = time.hour * 60 + time.min
  end
end
