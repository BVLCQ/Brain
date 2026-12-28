module OpportunityDrive
  # `opportunity_drive.copy_make`: one document of an opportunity's goes to the `Fontes` of its folder on his Drive, by his agent, with his yes to that very
  # document.
  class MakeCopy
    class << self
      def plan(params)
        copies, original = Entry.find!(params["code"]).copies, Brain::Extensions.code(params["original"])
        copies.making(original) || copies.refuse(original)
      end

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "original" => Brain::Extensions.code(params["original"]), "run" => Brain::Extensions::DriveCopies.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
