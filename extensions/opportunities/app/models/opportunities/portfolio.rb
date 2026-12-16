module Opportunities
  # Portfólio › Visão geral (K-02; Brain 2's portfolio.build and the panel's pf/visao): the counts, the funnel in stage
  # order, the opportunities by area and by goal, and the ranking by ICE. While `processes` is on, the overview adds the
  # active processes and the hours a month they take, read through their exported fields (spec/11 §5.2).
  class Portfolio
    FUNNEL_ORDER = Opportunity::STATUSES
    PROCESSES = "processes.process"

    # The opportunities, the prioritized ones and the hours a month their owners declared they would save (the dropped
    # left out); with `processes` on, the active processes and their hours a month too.
    def overview
      counts = { opportunities: opportunities.size, prioritized: opportunities.count { it.status == "priorizada" },
        gain_hours: opportunities.reject { it.status == "descartada" }.sum(0.0) { it.hours_saved || 0.0 } }

      if Brain::Extensions.on?(Opportunity::PROCESSES)
        active = Brain::Extensions.records(PROCESSES).select { it["status"] == "ativo" }
        counts.merge(processes: active.size, hours_per_month: active.sum(0.0) { it["hours_per_month"] || 0.0 })
      else
        counts
      end
    end

    def funnel
      FUNNEL_ORDER.index_with { |status| opportunities.count { it.status == status } }
    end

    def by_area
      opportunities.group_by(&:area_slug).transform_values { it.map(&:code) }
    end

    # By the goal each aims at; those with none yet under "".
    def by_goal
      opportunities.group_by { it.goal_code.to_s }.transform_values { it.map(&:code) }
    end

    # By the process each would improve; those with none under "". The link is kept while `processes` is off.
    def by_process
      opportunities.group_by { it.process_code.to_s }.transform_values { it.map(&:code) }
    end

    # The hours a month each area's opportunities would save, as declared, the dropped left out (as in `overview`).
    def gain_hours_by_area
      opportunities.reject { it.status == "descartada" }.group_by(&:area_slug).transform_values { it.sum(0.0) { it.hours_saved || 0.0 } }
    end

    # The open opportunities with an ICE score, the highest first.
    def ranking
      opportunities.select { it.score && Opportunity::CLOSED.exclude?(it.status) }.sort_by { [ -it.score, it.code ] }.map(&:code)
    end

    # Brain 2's keys; the matrix is Matrix's.
    def to_h
      { counts: overview, funnel:, by_area:, by_goal:, ranking: }
    end

    private
      def opportunities
        @opportunities ||= Opportunity.order(:code).to_a
      end
  end
end
