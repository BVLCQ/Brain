module OpportunityDrive
  # `opportunity_drive.rename_over` (J-08): Brain's names go over the ones somebody else gave the folder, or the one-pager Brain made in it, with his yes to those very names.
  class RenameFolderOver
    class << self
      def plan(params) = Entry.find!(params["code"]).to_rename_over || Entry.refuse(:opportunity_folder_no_his_name)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Renames.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
