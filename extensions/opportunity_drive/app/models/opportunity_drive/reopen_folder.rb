module OpportunityDrive
  # `opportunity_drive.reopen`: the undo of `opportunity_drive.close`. The [Done] Brain put comes off; of a folder in the trash, which only he restores, the agent
  # looks whether he did.
  class ReopenFolder
    class << self
      def plan(params) = Entry.find!(params["code"]).to_reopen || Entry.refuse(:opportunity_folder_not_closed)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Closings.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
