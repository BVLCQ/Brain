module OpportunityDrive
  # `opportunity_drive.bring_back` (Trazer de volta): the closing he put aside waits for him again.
  class BringClosingBack
    def self.call(params)
      entry = Entry.find!(params["code"])
      Entry.refuse(:opportunity_folder_not_aside) unless entry.aside?

      Brain::Extensions::Closings.bring_back!(Entry::DOOR, code: entry.code)
      { "code" => entry.code, "put_aside" => false }
    end
  end
end
