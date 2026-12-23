module Opportunities
  # What promoting an opportunity writes, worked out before anything is written (Opportunity::Promotable#promotion), frozen:
  # the node (its level, title, why and owner), the node it goes under as it stands now, the evidence, and the stage it
  # leaves and lands on, and the goal it aimed at when it lands in another. It is the one source of the three things that must agree (ADR-0003, #60): `lines` is what the
  # gate's dialog shows, `to_h` is what the owner's ticket binds, and `promote` writes these values and no others.
  # `problem_size` is how long the problem is, since a longer one is cut into the why.
  class Opportunity::Promotion < Data.define(:code, :level, :under, :title, :why, :problem_size, :owner, :evidence, :from, :to, :aimed)
    def lines
      [ node_line, under_line, aimed_line, why_line, cut_line, owner_line, say(:stage, code: word(code), from: stage(from), to: stage(to)),
        (say(:evidence, evidence:) if evidence) ].compact
    end

    private
      # The plan's own words for the new node, as Planejamento's dialogs say it.
      def node_line
        parent = word(under.code) if under
        line("planning.preview.#{level}_added", title:, goal: parent, project: parent)
      end

      def under_line
        say((level == "project" ? :under_goal : :under_project), code: word(under.code), title: under.title, status: word(under.status), goal: under.goal && word(under.goal)) if under
      end

      def aimed_line
        say((aimed[:title] ? :aimed : :aimed_gone), code: word(aimed[:code]), title: aimed[:title]) if aimed
      end

      def why_line
        field_line(:why, why) if why
      end

      def cut_line
        say(:why_cut, size: problem_size, kept: why.size) if why && why.size < problem_size
      end

      def owner_line
        field_line(:owner, word(owner)) if owner
      end

      def field_line(field, value)
        line("planning.preview.field", field: line("planning.diff.fields.#{field}"), value:)
      end

      def stage(status) = line("opportunities.stages.#{status}")
      def say(key, **values) = line("opportunities.promotion.preview.#{key}", **values)
      def line(...) = Brain::Extensions.line(...)
      def word(value) = Brain::Extensions.word(value)
  end
end
