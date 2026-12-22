module Opportunities
  # The `opportunities.status` command's class (P3-11b): Brain 2's `opportunity status`, the owner's act for any stage
  # but ideia, with the model's own reason for the laterals — the mover's form asks it, and the model refuses its
  # absence for whoever calls. A move to where the record already is records nothing and says so.
  class Status
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      before = opportunity.status
      opportunity.change_status(params["status"], reason: params["reason"], prov: params["prov"], source: params["source"])

      { "code" => opportunity.code, "status" => opportunity.status, "reason" => params["reason"].to_s.squish.presence,
        "changed" => (before == opportunity.status ? [] : %w[ status ]) }
    end

    # What the mover's select offers for this record (P3-11b, open point 4): no `em-andamento` while the opportunity
    # was not promoted — the promotion is the one way there, so the control does not offer what the model refuses.
    # The schema keeps the whole enum, and the model refuses the move for every caller.
    def self.choices_for(code)
      statuses = Opportunity::STATUSES.dup
      unless code && Opportunity.find_by(code: Brain::Extensions.code(code))&.promoted?
        statuses.delete(Opportunity::PROMOTED)
      end

      statuses
    end
  end
end
