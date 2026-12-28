module OpportunityDrive
  # `opportunity_drive.page_sync` (Atualizar o Resumo): the lines of the Resumo that Brain wrote in its one-pager, and that nobody touched since, take what Brain has
  # now, with his yes to exactly those lines.
  class SyncPage
    class << self
      def plan(params) = Entry.find!(params["code"]).one_pager.syncing || Entry.refuse(:opportunity_page_not_written)

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::OnePagers.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
