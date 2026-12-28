module OpportunityDrive
  # `opportunity_drive.sync` (J-05): his one yes, in person, to the folders Auto-sync makes with nobody asked. The Core writes its sheet and keeps it.
  class LetSync
    Plan = Data.define(:payload) do
      def to_h = payload
      def trouble = Brain::Extensions::Drive.standing_trouble(Entry::DOOR)
    end

    class << self
      def plan(_params)
        Entry.refuse(:opportunity_folder_no_root) if Brain::Extensions::Drive.root(Entry::DOOR).nil?
        Plan.new(payload: Brain::Extensions::Drive.standing_payload(Entry::DOOR) || Entry.refuse(:opportunity_folders_no_agent))
      end

      def call(params)
        Brain::Extensions::Drive.let(Entry::DOOR, payload: plan(params).payload, params:)
        { "state" => Brain::Extensions::Drive.standing(Entry::DOOR).state }
      end
    end
  end
end
