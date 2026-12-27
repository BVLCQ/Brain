module Focus
  # What is busy, from the last snapshots of the owner's calendar, whoever took them (spec/06 §3). An agent's connector lists the
  # events as JSON, with a due word on what is free and none on what is busy (docs/reports/google-connector.md), so an event is
  # busy unless it says `transparent` or `cancelled`, or he declined it. One that lasts the day takes the whole of it. Nor is an event of
  # Brain's own that stands as Brain wrote it: the next plan takes its place. It is Brain's when its mark says so and a plan here has that
  # block: anybody can write a mark in an invitation. One he moved, renamed or put something in is his, and busy.
  #
  # Nothing here is taken for free in silence: with no snapshot, or one that cannot be read, or events without a time or that
  # repeat without saying on which days, the page says so (`trouble`, `unread`), and it says when the calendar was read and the last day it knows of.
  class Agenda
    Commitment = Data.define(:title, :starts_at, :ends_at, :ours)
    Calendar = Brain::Extensions::Calendar
    KIND = "gcal"
    # A calendar read before this may have changed since.
    OLD = 1.day
    LISTS = %w[ events items ].freeze
    DAY = /\A\d{4}-\d{2}-\d{2}\z/
    CLOCK = /\A\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/

    attr_reader :unread

    def initialize(now:, readings: Brain::Extensions::Sources.latest_readings(KIND))
      @now, @readings, @unread = now, readings, 0
      @lists = readings.map { list_in(it.text.to_s) }
      found = @lists.compact.flatten(1).filter_map { event_of(it) }.sort_by { [ it.starts_at, it.ends_at ] }
      blocks = Plan.blocks_of(found.filter_map(&:ours).uniq)
      @ours, @events = found.partition { it.ours && blocks.include?([ it.ours, it.starts_at.to_i, it.ends_at.to_i ]) }
    end

    # When it was read; of two calendars, the older reading.
    def read_at = @readings.map(&:read_at).min&.in_time_zone(@now.time_zone)

    def codes = @readings.map(&:code).sort

    # Why it does not say what is busy: `none` was read, or one is `unreadable`; nil when it does.
    def trouble
      if @readings.empty? then "none"
      elsif @lists.any?(&:nil?) then "unreadable"
      end
    end

    def old? = read_at.present? && read_at < @now - OLD

    # The last day with a commitment: nobody knows whether what comes after it was read.
    def last_day = @events.last&.starts_at&.to_date

    # What is busy from the first moment to the last one.
    def busy(from, to)
      @events.select { it.starts_at < to && it.ends_at > from }
    end

    # The block of Brain's that is going on: no new plan begins over it.
    def under_way = @ours.select { it.starts_at <= @now && it.ends_at > @now }

    private
      # The events of a snapshot: the JSON it is, or the JSON inside it (an agent's header, a code fence). Nil when there is none: a text
      # has brackets of its own ("[1]", "- [ ]"), so only a list with its name may be empty.
      def list_in(text)
        bare = text.lines.reject { it.start_with?("_pull:") }.join
        [ bare, bare[/\{.*\}/m], bare[/\[.*\]/m] ].compact.each do |piece|
          found = JSON.parse(piece)
          named = found.values_at(*LISTS).compact.first if found.is_a?(Hash)
          list = named || found
          return list if list.is_a?(Array) && list.all?(Hash) && (named || list.any? { it.key?("start") || it.key?("startTime") })
        rescue JSON::ParserError
          next
        end
        nil
      end

      # Nil for what is free. One that cannot be placed in time is counted, and so is one that repeats and came once, with its rule
      # in place of its days: the day it came with is busy, and the others are not known.
      def event_of(fields)
        return if free?(fields)

        zone = fields["timeZone"]
        from, to = moment(fields["start"] || fields["startTime"], zone), moment(fields["end"] || fields["endTime"], zone)
        placed = from && to && from < to
        @unread += 1 if !placed || repeats_unsaid?(fields)

        title = fields["summary"] || fields["title"]
        Commitment.new(title: one_line(title), starts_at: from, ends_at: to, ours: (marked(fields, title, from, to) unless Calendar.touched?(fields))) if placed
      end

      # The code of the plan its mark names.
      def marked(fields, title, from, to) = Calendar.own?(title:, description: fields["description"], from:, to:)

      def free?(fields)
        fields["status"] == "cancelled" || fields["transparency"] == "transparent" || fields["availability"].to_s.end_with?("FREE") || declined?(fields["attendees"])
      end

      def declined?(attendees)
        attendees.is_a?(Array) && attendees.grep(Hash).any? { it["self"] == true && it["responseStatus"].to_s.casecmp?("declined") }
      end

      # The rule of an event that repeats; one of its days names the event it is a day of.
      def repeats_unsaid?(fields)
        fields.values_at("recurrence", "recurrenceData").any?(&:present?) && fields["recurringEventId"].blank?
      end

      def moment(value, zone)
        value, zone = value["dateTime"] || value["date"], value["timeZone"] || zone if value.is_a?(Hash)
        case value.to_s
        when DAY then @now.time_zone.parse(value)
        when CLOCK then (ActiveSupport::TimeZone[zone.to_s] || @now.time_zone).parse(value).in_time_zone(@now.time_zone)
        end
      rescue ArgumentError
        nil
      end

      # Somebody else wrote it: one line, with nothing that hides or turns the text.
      def one_line(text) = text.to_s.gsub(/\p{C}/, " ").squish.truncate(80)
  end
end
