module Opportunities
  # What promoting an opportunity writes, worked out before anything is written (Opportunity::Promotable#promotion), frozen:
  # the node (its level, title, why and owner), the node it goes under as it stands now, the evidence, and the stage it
  # leaves and lands on, and the goal it aimed at when it lands in another. It is the one source of the three things that must agree (ADR-0003, #60): `lines` is what the
  # gate's dialog shows, `to_h` is what the owner's ticket binds, and `promote` writes these values and no others.
  # `problem_size` is how long the problem is, since a longer one is cut into the why.
  class Opportunity::Promotion < Data.define(:code, :level, :under, :title, :why, :problem_size, :owner, :evidence, :from, :to, :aimed)
    def lines
      [ node_line, under_line, aimed_line, why_line, cut_line, field_line(:owner, owner), words(:stage, code:, from: stage(from), to: stage(to)),
        (words(:evidence, evidence:) if evidence) ].compact
    end

    private
      # The plan's own words for the new node, as Planejamento's dialogs say it.
      def node_line
        I18n.t("planning.preview.#{level}_added", title:, goal: under&.code, project: under&.code)
      end

      def under_line
        words((level == "project" ? :under_goal : :under_project), code: under.code, title: under.title, status: under.status, goal: under.goal) if under
      end

      def aimed_line
        words((aimed[:title] ? :aimed : :aimed_gone), **aimed) if aimed
      end

      def why_line
        field_line(:why, why)
      end

      def cut_line
        words(:why_cut, size: problem_size, kept: why.size) if why && why.size < problem_size
      end

      def field_line(field, value)
        I18n.t("planning.preview.field", field: I18n.t(field, scope: "planning.diff.fields"), value:) if value
      end

      def stage(status)
        I18n.t(status, scope: "opportunities.stages")
      end

      def words(key, **values)
        I18n.t(key, scope: "opportunities.promotion.preview", **values)
      end
  end
end
