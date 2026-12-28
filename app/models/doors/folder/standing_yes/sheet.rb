# His standing yes as he reads it before he gives it (Doors::Folder::StandingYes): what goes out with nobody asked, how often, what never does,
# and what stops it.
class Doors::Folder::StandingYes::Sheet
  LINES = %w[ not_yet what others how_many when looks_first not_again unknown never shared ends knows ].freeze

  def initialize(payload)
    @payload = payload
  end

  def lines = said.map { Gate::Line.say("doors.folder.standing.sheet.#{it}", **(it == "how_many" ? { limit: @payload["per_round"] } : {})) }
  def destination = Doors::Folder::Sheet.new(@payload).destination

  private
    def said = Doors::AgentRun.connectors_alone? ? LINES - [ "not_yet" ] : LINES
end
