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

    # What promoting would write, written nowhere, or the refusal: what the model refuses, it refuses before the owner's
    # gate is asked (P3-11a's reading 4), for a level, a title or a target that cannot be needs nobody's yes. `level` may
    # be left out: a goal means a project under it, a project a deliverable under it.
    def promotion(level: nil, goal: nil, project: nil, title: nil, evidence: nil)
      level = promotion_level(level, goal, project)
      under = promotion_target(level, goal, project)
      refuse_to(:promoted, :already_promoted, where: [ deliverable_code, project_code, goal_code ].compact.join(" · ")) if promoted?
      # Only a new goal keeps a why, so only its promotion reads the problem.
      problem = self.problem.to_s.squish if level == "goal"

      Opportunity::Promotion.new(code:, level:, under:, title: self.class.clean_title(:promoted, title.to_s.strip.presence || self.title),
        why: problem&.first(WHY_LENGTH)&.strip.presence, problem_size: problem&.size,
        owner: (Brain::Extensions::People.resolve("eu") if level == "project"), evidence: evidence.presence,
        from: status, to: Opportunity::PROMOTED, aimed: aimed_elsewhere(level, under))
    end

    # Writes the promotion as it is worked out now: behind the command's gate, in the transaction that compared it with the
    # one the owner saw. Promoting is irreversible here: the node stays in the plan, and the owner removes it there while
    # it has no history.
    def promote(reason: nil, occurred_on: nil, **target)
      planned = promotion(**target)
      require_owner_gate(:promoted, :promotion_gate)

      transaction do
        node = Brain::Extensions::Planning.add(planned.level, under: planned.under&.code, title: planned.title, why: planned.why, owner: planned.owner,
          reason: reason.presence || I18n.t("opportunities.promotion.reason", code:, title:), evidence: planned.evidence)

        update!(promoted_level: planned.level, goal_code: node.goal, project_code: node.project, deliverable_code: (node.code if planned.level == "deliverable"), status: planned.to)
        track_event :promoted, occurred_on:, particulars: { level: planned.level, node: node.code, goal: node.goal, project: node.project, before: planned.from, after: status,
          aimed: planned.aimed&.fetch(:code) }.compact
      end
      self
    end

    private
      # His promotion gives it the goal of the node it became, in the place of the one it aimed at, as an edit would (D-11).
      def words_of(event)
        return super unless event.action == "opportunity_promoted"

        [ [ :revised, { "before" => { "goal" => event.particulars["aimed"] }, "after" => { "goal" => event.particulars["goal"] } } ] ]
      end

      def promotion_level(level, goal, project)
        level = level.presence&.to_s || (project.present? ? "deliverable" : ("project" if goal.present?))
        level.in?(LEVELS) ? level : refuse_to(:promoted, :level_invalid, field: :level, levels: LEVELS.join(", "))
      end

      # The goal it aimed at until now, when the promotion puts it in another: it is overwritten, so the owner is told, by its
      # code alone when the plan holds it no more.
      def aimed_elsewhere(level, under)
        { code: goal_code, title: Brain::Extensions::Planning.node(goal_code)&.title }.freeze if goal_code && (level == "goal" || under.goal != goal_code)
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
        node&.level == level ? node : refuse_to(:promoted, :target_missing, field: level, value: code, level:)
      end
  end
end
