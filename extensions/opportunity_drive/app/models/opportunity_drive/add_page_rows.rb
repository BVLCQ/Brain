module OpportunityDrive
  # `opportunity_drive.page_add_rows` (Acrescentar ao Resumo): the rows a version of Brain brought after it wrote the one-pager are put in its Resumo, while nobody changed the text of the document,
  # with his yes to exactly those rows.
  class AddPageRows
    class << self
      def plan(params)
        one_pager = Entry.find!(params["code"]).one_pager
        one_pager.adding || Entry.refuse(one_pager.unadded, why: one_pager.barred)
      end

      def call(params)
        { "code" => Brain::Extensions.code(params["code"]), "run" => Brain::Extensions::OnePagers.send_out(Entry::DOOR, payload: plan(params).payload, params:) }
      end
    end
  end
end
