module OpportunityDrive
  # His standing yes, for the page: whether it stands, what ended it, and the opportunities a round would make a folder for.
  class Sync
    delegate :state, :on?, :why, :since, :rounds, to: :standing

    def missing = @missing ||= Brain::Extensions::Drive.missing(Entry::DOOR, Entry.still_open)
    # Those that hold the rounds, until he settles them.
    def held = @held ||= Brain::Extensions::Drive.held(Entry::DOOR, Entry.still_open)
    # Whether the next round takes this one.
    def takes?(code) = on? && held.empty? && missing.include?(code)

    private
      def standing = @standing ||= Brain::Extensions::Drive.standing(Entry::DOOR)
  end
end
