module OpportunityDrive
  # `opportunity_drive.remove` (Desfazer): the undo of `opportunity_drive.make`. The folder Brain made goes to Drive's trash, while it is as
  # Brain left it and there is nothing of his inside.
  class RemoveFolder
    class << self
      def plan(params) = Entry.find!(params["code"]).removing || Entry.refuse(:opportunity_folder_not_brains)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Drive.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
