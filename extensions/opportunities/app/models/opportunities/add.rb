module Opportunities
  # The `opportunities.add` command's class (P3-11b), called by the Core with the checked params (spec/11 §4), as the
  # extension: the opportunity is recorded through the model, which names the caller's voice on its event and the
  # source an agent states. One too like another still open is refused with its candidates (Opportunity::Duplicable). Its
  # answer is the envelope's `data`, with which of the codes named were alike when any was named; its `code` is where the
  # owner's page lands.
  class Add
    def self.call(params)
      opportunity = Opportunity.add_unlike(**params.transform_keys(&:to_sym))

      { "code" => opportunity.code, "title" => opportunity.title, "area" => opportunity.area_slug, "status" => opportunity.status,
        **(params.key?("not_duplicate_of") ? { "not_duplicate_of" => opportunity.told_apart } : {}) }
    end
  end
end
