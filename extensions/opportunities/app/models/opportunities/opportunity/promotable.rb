module Opportunities
  # Promotion (Brain 2's `opportunity promote`): the opportunity becomes a node of the plan at the level the owner
  # chooses (a new goal, a project under a goal, or a deliverable under a project), behind the Core's structural gate,
  # which writes the node's PlanChange. It then moves to em-andamento, the one way there, and keeps the codes of the
  # nodes it now lives in. An opportunity is promoted once.
  module Opportunity::Promotable
    extend ActiveSupport::Concern

    LEVELS = Brain::Extensions::Planning::LEVELS
    WHY_LENGTH = 160

    included do
      acts :promoted, as: :owner_act,
        irreversible: "o nó criado fica no plano; tirá-lo é remover o nó no Planejamento, enquanto ele não tiver histórico"
    end

    def promoted?
      promoted_level.present?
    end

    # `level` may be left out: a goal means a project under it, a project a deliverable under it. Promoting is
    # irreversible here: the node stays in the plan, and the owner removes it there while it has no history.
    def promote(level: nil, goal: nil, project: nil, title: nil, reason: nil, evidence: nil, occurred_on: nil)
      # What the model refuses, it refuses before the owner's gate is asked (P3-11a's reading 4): a level or a target
      # the plan does not have needs nobody's yes, so whoever asks reads it as it is.
      level = promotion_level(level, goal, project)
      under = promotion_target(level, goal, project)
      refuse_to(:promoted, :already_promoted, where: [ deliverable_code, project_code, goal_code ].compact.join(" · ")) if promoted?
      require_owner_gate(:promoted, :promotion_gate)

      transaction do
        node = Brain::Extensions::Planning.add(level, under:, title: title.to_s.strip.presence || self.title, why: problem.to_s.squish.first(WHY_LENGTH).presence,
          owner: (Brain::Extensions::People.resolve("eu") if level == "project"), reason: reason.presence || I18n.t("opportunities.promotion.reason", code:, title: self.title), evidence:)

        before = status
        update!(promoted_level: level, goal_code: node.goal, project_code: node.project, deliverable_code: (node.code if level == "deliverable"), status: Opportunity::PROMOTED)
        track_event :promoted, occurred_on:, particulars: { level:, node: node.code, goal: node.goal, project: node.project, before:, after: status }.compact
      end
      self
    end

    private
      def promotion_level(level, goal, project)
        level = level.presence&.to_s || (project.present? ? "deliverable" : ("project" if goal.present?))
        level.in?(LEVELS) ? level : refuse_to(:promoted, :level_invalid, field: :level, levels: LEVELS.join(", "))
      end

      # The parent the new node goes under, as Brain 2's _promote checks it: none for a goal, an existing goal for a
      # project, an existing project for a deliverable, and nothing else alongside.
      def promotion_target(level, goal, project)
        case level
        when "goal"
          refuse_to(:promoted, :goal_takes_no_target) if goal.present? || project.present?
        when "project"
          refuse_to(:promoted, :project_takes_goal) if project.present? || goal.blank?
          existing(goal, "goal")
        else
          refuse_to(:promoted, :deliverable_takes_project) if goal.present? || project.blank?
          existing(project, "project")
        end
      end

      def existing(code, level)
        node = Brain::Extensions::Planning.node(code)
        node&.level == level ? node.code : refuse_to(:promoted, :target_missing, field: level, value: code, level:)
      end
  end
end
