module Opportunities
  # The `opportunities.promote` command's class (P3-11b): Brain 2's `opportunity promote`, the owner's act behind the
  # structural gate. It grows the plan through the Core's `Brain::Extensions::Planning.add` (one writer, D-04), which
  # writes every level's PlanChange with the caller's approval, and moves the opportunity to em-andamento — the one
  # way there. Promoting is irreversible: the node stays in the plan.
  class Promote
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      opportunity.promote(**target(params), reason: params["reason"])

      { "code" => opportunity.code, "status" => opportunity.status, "level" => opportunity.promoted_level,
        "node" => (opportunity.deliverable_code || opportunity.project_code || opportunity.goal_code) }
    end

    # What `call` would write with these params, which the structural gate shows and binds (spec/11 §4).
    def self.plan(params)
      Opportunity.find_by_code!(params["code"]).promotion(**target(params))
    end

    def self.target(params)
      { level: params["level"], goal: params["goal"], project: params["project"], title: params["title"], evidence: params["evidence"] }
    end
    private_class_method :target
  end
end
