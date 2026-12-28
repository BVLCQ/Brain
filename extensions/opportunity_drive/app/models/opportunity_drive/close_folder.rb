module OpportunityDrive
  # `opportunity_drive.close` (J-08): the folder of an opportunity that ended is closed, with his yes to that one. A delivered one gets [Done] before its name, and
  # its one-pager's; a dropped one goes to Drive's trash, once he read what is inside, which a first yes sends the agent to look at.
  class CloseFolder
    class << self
      def plan(params) = Entry.find!(params["code"]).then { it.to_close || Entry.refuse(it.ended? ? :opportunity_folder_nothing_to_close : :opportunity_folder_not_ended) }

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Closings.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
