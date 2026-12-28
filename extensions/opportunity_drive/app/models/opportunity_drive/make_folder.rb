module OpportunityDrive
  # `opportunity_drive.make`: one opportunity's folder goes to his Drive, by his agent, with his yes to that very folder.
  class MakeFolder
    class << self
      def plan(params) = Entry.find!(params["code"]).then { it.making || Entry.refuse(it.unmade) }

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::Drive.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
