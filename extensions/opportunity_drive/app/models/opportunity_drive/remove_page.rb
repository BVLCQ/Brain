module OpportunityDrive
  # `opportunity_drive.page_remove` (Desfazer): the undo of `opportunity_drive.page_make`. The one-pager Brain made goes to Drive's trash, while it is
  # as Brain left it.
  class RemovePage
    class << self
      def plan(params) = Entry.find!(params["code"]).then { it.one_pager.removing || Entry.refuse(it.marked? ? :opportunity_folder_closed : :opportunity_page_not_brains) }

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::OnePagers.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
