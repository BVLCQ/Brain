module OpportunityDrive
  # `opportunity_drive.rename` (J-08): the folder, and the one-pager Brain made in it, take the name the opportunity's title gives now, at one press of his, or by his words, with no gate:
  # it keeps what Brain created. Names nobody read are read first. One somebody else gave is `opportunity_drive.rename_over`'s to change.
  class RenameFolder
    class << self
      def plan(params)
        entry = Entry.find!(params["code"])
        entry.to_rename || Entry.refuse(entry.to_rename_over ? :opportunity_folder_his_name : :opportunity_folder_nothing_to_rename)
      end

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Renames.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
