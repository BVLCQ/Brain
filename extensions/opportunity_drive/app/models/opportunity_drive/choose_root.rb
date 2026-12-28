module OpportunityDrive
  # `opportunity_drive.root`: the folder of his Drive the opportunities' folders go in. He names it in person; the Core keeps it with the door.
  class ChooseRoot
    def self.call(params) = { "root" => Brain::Extensions::Drive.set_root(Entry::DOOR, params["folder"]).id }
  end
end
