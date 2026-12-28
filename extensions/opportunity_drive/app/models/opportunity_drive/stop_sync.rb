module OpportunityDrive
  # `opportunity_drive.sync_stop` (Parar): he takes his standing yes back. A round under way makes no other folder.
  class StopSync
    def self.call(_params)
      Brain::Extensions::Drive.stop(Entry::DOOR)
      { "state" => Brain::Extensions::Drive.standing(Entry::DOOR).state }
    end
  end
end
