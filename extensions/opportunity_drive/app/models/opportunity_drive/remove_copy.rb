module OpportunityDrive
  # `opportunity_drive.copy_remove` (Desfazer): the undo of `opportunity_drive.copy_make`. The copy Brain made goes to Drive's trash, while it is as Brain left
  # it. The original stays in Brain.
  class RemoveCopy
    class << self
      def plan(params) = Entry.find!(params["code"]).copies.removing(Brain::Extensions.code(params["original"])) || Entry.refuse(:opportunity_copy_not_brains)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "original" => Brain::Extensions.code(params["original"]), "run" => Brain::Extensions::DriveCopies.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
