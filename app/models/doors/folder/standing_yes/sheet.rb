# His standing yes as he reads it before he gives it (Doors::Folder::StandingYes): what goes out with nobody asked, how often, what never does,
# and what stops it.
class Doors::Folder::StandingYes::Sheet
  LINES = %w[ what others how_many when looks_first not_again unknown never shared ends knows ].freeze

  def initialize(payload)
    @payload = payload
  end

  def lines = LINES.map { Gate::Line.say("doors.folder.standing.sheet.#{it}", **(it == "how_many" ? { limit: @payload["per_round"] } : {})) }
  def destination = Doors::Folder::Sheet.new(@payload).destination
end
