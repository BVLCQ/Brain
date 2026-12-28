module OpportunityDrive
  # `opportunity_drive.page_make`: one opportunity's one-pager goes to its folder on his Drive, by his agent, with his yes to that very text.
  class MakePage
    class << self
      def plan(params)
        one_pager = Entry.find!(params["code"]).one_pager
        one_pager.making(params["detail"]) || Entry.refuse(one_pager.unmade(params["detail"]))
      end

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::OnePagers.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
