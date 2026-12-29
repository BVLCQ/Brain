module OpportunityDrive
  # `opportunity_drive.rename_back`: the undo of `opportunity_drive.rename` and of `opportunity_drive.rename_over`, at one press too. The names of before come back, while the ones
  # Brain gave are still there: one somebody gave since stays.
  class RenameFolderBack
    class << self
      def plan(params) = Entry.find!(params["code"]).to_rename_back || Entry.refuse(:opportunity_folder_not_renamed)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Renames.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
