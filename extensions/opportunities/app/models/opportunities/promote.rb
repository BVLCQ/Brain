module Opportunities
  # The `opportunities.promote` command's class (P3-11b): Brain 2's `opportunity promote`, the owner's act behind the
  # structural gate. It grows the plan through the Core's `Brain::Extensions::Planning.add` (one writer, D-04), which
  # writes every level's PlanChange with the caller's approval, and moves the opportunity to em-andamento — the one
  # way there. Promoting is irreversible: the node stays in the plan.
  class Promote
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      opportunity.promote(level: params["level"], goal: params["goal"], project: params["project"], title: params["title"],
        reason: params["reason"], evidence: params["evidence"])

      { "code" => opportunity.code, "status" => opportunity.status, "level" => opportunity.promoted_level,
        "node" => (opportunity.deliverable_code || opportunity.project_code || opportunity.goal_code) }
    end

    # The lines the structural gate's dialog shows of the promotion (P3-09's way): what will be created, and where,
    # worded as the plan's own previews. Their limit: the caller's `goal`/`project` are named as they came, before the
    # model validates them, so a stale target shows its raw code ("novo projeto sob GOAL-404") — harmless, for the
    # model refuses `target_missing` before the gate grants anything, and the approval binds the lines as shown.
    def self.preview_lines(params)
      opportunity = Opportunity.find_by(code: Brain::Extensions.code(params["code"]))
      return [] unless opportunity

      title = params["title"].to_s.strip.presence || opportunity.title
      level = params["level"].presence&.to_s || (params["project"].present? ? "deliverable" : ("project" if params["goal"].present?))

      case level
      when "goal" then [ I18n.t("planning.preview.goal_added", title:) ]
      when "project" then [ I18n.t("planning.preview.project_added", goal: params["goal"], title:) ]
      else [ I18n.t("planning.preview.deliverable_added", project: params["project"], title:) ]
      end
    end
  end
end
