module Focus
  # The plan as a calendar's file (`.ics`, RFC 5545), for him to import: no agent, no door and nothing sent (J-01). Brain does not
  # know whether he imported it, so it cannot undo it there, and the page says so. A block keeps its `UID`, so a calendar that knows
  # it takes a plan he moved for the same events.
  class CalendarFile
    TYPE = "text/calendar;charset=utf-8"
    # The longest a line may be, in bytes.
    LINE = 75

    attr_reader :entries

    def initialize(plan, now: Brain::Extensions.now)
      @plan, @now = plan, now
      @entries = Entry.ahead(plan, now)
    end

    def any? = entries.any?
    def name = "#{@plan.code.downcase}.ics"

    # The address of a link that downloads it.
    def href = "data:#{TYPE};base64,#{Base64.strict_encode64(to_s)}"

    def to_s
      [ "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Brain//Foco//PT", "CALSCALE:GREGORIAN", "METHOD:PUBLISH", *entries.flat_map { event(it) }, "END:VCALENDAR" ]
        .map { "#{fold(it)}\r\n" }.join
    end

    private
      def event(entry)
        [ "BEGIN:VEVENT", "UID:#{@plan.code.downcase}-#{entry.block.number}@brain", "DTSTAMP:#{utc(@now)}", "DTSTART:#{utc(entry.block.starts_at)}", "DTEND:#{utc(entry.block.ends_at)}",
          "SUMMARY:#{text(entry.title)}", "DESCRIPTION:#{text(entry.description)}", "CLASS:PRIVATE", "TRANSP:OPAQUE", "END:VEVENT" ]
      end

      def utc(time) = time.utc.strftime("%Y%m%dT%H%M%SZ")

      # A title is a value of the file and never a line of it.
      def text(value) = value.gsub(/[\\;,]/) { "\\#{it}" }.gsub(/\R/, "\\n")

      def fold(line)
        line.each_char.with_object([ +"" ]) do |char, lines|
          lines << +" " if lines.last.bytesize + char.bytesize > LINE
          lines.last << char
        end.join("\r\n")
      end
  end
end
