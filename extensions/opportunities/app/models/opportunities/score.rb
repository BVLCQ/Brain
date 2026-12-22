module Opportunities
  # The `opportunities.score` command's class (P3-11b): Brain 2's `opportunity score`. The three axes against the
  # rubric are the rating; the score itself is the model's product, never an input. An agent's or an unattended run's
  # axes are a suggestion (shown in pink with its reason); `confirm` takes a suggestion as the owner's. Both shapes at
  # once, or neither, is refused before the model is asked.
  class Score
    AXES = Opportunity::Rubric::AXES

    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      axes = params.slice(*AXES.map(&:to_s)).compact_blank

      if params["confirm"]
        raise Opportunity.refusal(:scored, :score_confirmed, field: "confirm") if axes.any?

        opportunity.confirm_ice
      elsif axes.size == AXES.size
        opportunity.rate(**axes.symbolize_keys, reason: params["reason"], prov: params["prov"], source: params["source"])
      else
        raise Opportunity.refusal(:scored, :score_missing, field: "impact")
      end

      { "code" => opportunity.code, "score" => opportunity.score, "suggested" => opportunity.ice_suggested,
        "impact" => opportunity.impact, "confidence" => opportunity.confidence, "ease" => opportunity.ease }
    end
  end
end
