module Opportunities
  # The `opportunities.evidence` command's class (P3-11b): Brain 2's `opportunity evidence`, one more source that
  # backs the opportunity. Evidence only accumulates, so it has no undo.
  class AddEvidence
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      opportunity.add_evidence(source: params["source"], prov: params["prov"])

      { "code" => opportunity.code, "evidence" => params["source"].to_s.strip, "count" => opportunity.evidence_count }
    end
  end
end
