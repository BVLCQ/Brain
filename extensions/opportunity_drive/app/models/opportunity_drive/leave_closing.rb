module OpportunityDrive
  # `opportunity_drive.later` (Agora não): the closing that waits for him leaves the list and Revisão, until what waits is another thing.
  class LeaveClosing
    def self.call(params)
      entry = Entry.find!(params["code"])
      Entry.refuse(:opportunity_folder_nothing_waits) unless entry.closing_waits?

      Brain::Extensions::Closings.put_aside!(Entry::DOOR, code: entry.code, payload: entry.to_close.payload)
      { "code" => entry.code, "put_aside" => true }
    end
  end
end
