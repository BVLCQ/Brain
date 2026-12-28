# A copy's payload as he reads it before his yes (Doors::Copy): what happens, in which folder, what the agent does first, and who will see it. The text of
# the file is apart, in a box of its own (Gate::Document).
class Doors::Copy::Sheet
  def initialize(payload)
    @payload = payload
  end

  def lines
    said = if @payload["act"] == Doors::Copy::COPY
      [ @payload["file"] ? "check" : "copy", *("unsure" if @payload["unsure"]), *Doors::Copy::WARNINGS.select { @payload[it] }, "shelf", "looks_first", "stays_as_it_is" ]
    else
      %w[ trash only_as_left shelf_stays for_30_days ]
    end
    [ *said, "never", "knows" ].map { say(it) }
  end

  def destination
    agent = Harness.find_by(slug: @payload["agent"])&.name
    I18n.t(agent ? "by" : "nobody", scope: "doors.copy.sheet.destination", folder: @payload["folder"], agent:)
  end

  private
    def say(key)
      values = { name: @payload["name"], original: Gate::Line.id(@payload["original"]), id: @payload["file"], at: (moment(@payload[key]) if key.in?(Doors::Copy::WARNINGS)) }
      Gate::Line.say("doors.copy.sheet.#{key}", **values.slice(*I18n.t!("doors.copy.sheet.#{key}").scan(/%\{(\w+)\}/).flatten.map(&:to_sym)))
    end

    # A day and its hour, as the payload's shape has them.
    def moment(at)
      Gate::Line.join([ Date.strptime(at, "%d/%m/%Y"), Gate::Line.id(at.last(5)) ], " ")
    rescue Date::Error
      at
    end
end
