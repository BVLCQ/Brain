# A folder's payload as he reads it before his yes (Doors::Folder): what happens to it, in which root, and what the agent does first.
class Doors::Folder::Sheet
  # The warnings that say when.
  DATED = %w[ restored imported ].freeze

  def initialize(payload)
    @payload = payload
  end

  def lines
    first = @payload["act"] == Doors::Folder::TRASH ? "trash" : (@payload["folder"] ? "check" : "make")
    said = @payload["act"] == Doors::Folder::TRASH ? %w[ only_as_left for_30_days ] : [ *("unsure" if @payload["unsure"]), *Doors::Folder::WARNINGS.select { @payload[it] }, "looks_first" ]

    [ say(first, name: @payload["name"], id: @payload["folder"]), *said.map { say(it, code: Gate::Line.id(@payload["code"]), id: @payload["elsewhere"], at: (moment(@payload[it]) if it.in?(DATED))) }, say("never"), say("knows") ]
  end

  def destination
    agent = Harness.find_by(slug: @payload["agent"])&.name
    I18n.t(agent ? "doors.folder.sheet.destination.by" : "doors.folder.sheet.destination.nobody", root: @payload["root"], agent:)
  end

  private
    def say(key, **values) = Gate::Line.say("doors.folder.sheet.#{key}", **values.slice(*used(key)))
    # A day and its hour. What is none is somebody's text.
    def moment(at)
      Gate::Line.join([ Date.strptime(at, "%d/%m/%Y"), Gate::Line.id(at.last(5)) ], " ")
    rescue Date::Error
      at
    end

    def used(key) = I18n.t!("doors.folder.sheet.#{key}").scan(/%\{(\w+)\}/).flatten.map(&:to_sym)
end
