module Opportunities
  # The `opportunities.add` command's class (P3-11b), called by the Core with the checked params (spec/11 §4), as the
  # extension: the opportunity is recorded through the model, which names the caller's voice on its event and the
  # source an agent states. Its answer is the envelope's `data`; its `code` is where the owner's page lands.
  class Add
    def self.call(params)
      opportunity = Opportunity.add(**params.transform_keys(&:to_sym))

      { "code" => opportunity.code, "title" => opportunity.title, "area" => opportunity.area_slug, "status" => opportunity.status }
    end
  end
end
