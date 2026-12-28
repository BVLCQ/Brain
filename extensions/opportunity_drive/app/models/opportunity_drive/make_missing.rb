module OpportunityDrive
  # What a round of Auto-sync does under his standing yes (J-05, spec/07 §5 step 4): the folders of the open opportunities that have none. The
  # Core runs it, and asks here again before each one which are open.
  class MakeMissing
    def self.call
      Brain::Extensions::Drive.make_missing(Entry::DOOR, command: "opportunity_drive.make", listed: -> { Entry.still_open })
    end
  end
end
