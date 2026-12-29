module OpportunityDrive
  # `opportunity_drive.page_suggest` (Deixar uma sugestão): a text for the Detalhamento goes to the one-pager Brain wrote as a suggestion, which he takes or refuses there, with his yes to that very
  # text. With none, the agent only looks at what became of the ones that wait (Conferir as sugestões).
  class SuggestPage
    class << self
      def plan(params)
        one_pager = Entry.find!(params["code"]).one_pager
        one_pager.suggesting(params["detail"]) || Entry.refuse(one_pager.unsuggested)
      end

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::OnePagers.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
