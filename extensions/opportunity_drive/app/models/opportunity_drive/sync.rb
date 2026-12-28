module OpportunityDrive
  # His standing yes, for the page: whether it stands, what ended it, and the opportunities a round would make a folder for.
  class Sync
    delegate :state, :on?, :why, :since, :rounds, to: :standing

    def missing = @missing ||= Brain::Extensions::Drive.missing(Entry::DOOR, Entry.still_open)
    # Those that hold the rounds, until he settles them.
    def held = @held ||= Brain::Extensions::Drive.held(Entry::DOOR, Entry.still_open)
    # Why no round makes any for now, in words, or nil.
    def hidden
      return @hidden if defined?(@hidden)

      @hidden = on? ? Brain::Extensions::Drive.hidden(Entry::DOOR) : nil
    end
    # Whether a round has his connector, so that what it will do can be said.
    def in_rounds? = Brain::Extensions::Drive.in_rounds?
    # Whether the next round takes this one.
    def takes?(code) = on? && in_rounds? && held.empty? && missing.include?(code)

    private
      def standing = @standing ||= Brain::Extensions::Drive.standing(Entry::DOOR)
  end
end
