module Opportunities
  # Portfólio › Visão geral (spec/04 §4; the owner's pick A of `portfolio`, "Painel em duas colunas"): the numbers
  # Portfolio#overview counts, the funnel in stage order beside the cuts by process (while `processes` is on), by area
  # and by goal. Every number links to what it counts: a stage to the board with its column marked, an area to the board
  # filtered by it. Read in a fixed number of queries, however many opportunities, processes and goals there are.
  class Overview
    Number = Data.define(:key, :value, :path)
    Stage = Data.define(:status, :count, :path)
    Cut = Data.define(:code, :title, :count, :hours, :path)

    BOARD = "/portfolio?aba=oportunidades"

    def initialize(processes_on:)
      @processes_on = processes_on
    end

    def any?
      counts[:opportunities].positive?
    end

    def processes_on?
      @processes_on
    end

    # The opportunities, the prioritized ones and the hours they would save; with `processes` on, the active processes
    # and the hours a month they take.
    def numbers
      [ Number.new(:opportunities, counts[:opportunities], BOARD),
        Number.new(:prioritized, counts[:prioritized], self.class.stage_path("priorizada")),
        Number.new(:gain_hours, counts[:gain_hours], BOARD),
        *([ Number.new(:processes, counts[:processes], PortfolioPage::PROCESSES_PATH),
          Number.new(:hours_per_month, counts[:hours_per_month], PortfolioPage::PROCESSES_PATH) ] if processes_on?) ]
    end

    # The seven stages of the flow, each with its count; the bar's scale is the fullest stage's.
    def funnel
      flow.map { Stage.new(status: it, count: portfolio.funnel[it], path: self.class.stage_path(it)) }
    end

    def funnel_max
      [ funnel.map(&:count).max.to_i, 1 ].max
    end

    # The two stages out of the flow, em-espera and descartada.
    def laterals
      Opportunity::LATERALS.map { Stage.new(status: it, count: portfolio.funnel[it], path: self.class.stage_path(it)) }
    end

    # The active processes, each with how many opportunities would improve it and the hours a month it takes.
    def by_process
      if processes_on?
        linked = portfolio.by_process
        Brain::Extensions.records(Portfolio::PROCESSES).select { it["status"] == "ativo" }.map do |process|
          Cut.new(code: process["code"], title: process["title"], count: linked.fetch(process["code"], []).size,
            hours: process["hours_per_month"], path: "#{PortfolioPage::PROCESSES_PATH}/#{process["code"]}")
        end
      else
        []
      end
    end

    # Every area, with its opportunities and the hours they would save.
    def by_area
      codes, hours = portfolio.by_area, portfolio.gain_hours_by_area

      Brain::Extensions::Areas.all.map do |area|
        Cut.new(code: area.slug, title: area.name, count: codes.fetch(area.slug, []).size, hours: hours[area.slug].to_f,
          path: "#{BOARD}&area=#{area.slug}")
      end
    end

    # The goals the opportunities aim at, in the plan's order, then how many aim at none yet (code nil).
    def by_goal
      aimed = portfolio.by_goal.except("")
      nodes = Brain::Extensions::Planning.nodes(aimed.keys)
      goals = aimed.filter_map do |code, codes|
        if (node = nodes[code])
          Cut.new(code: node.code, title: node.title, count: codes.size, hours: nil, path: "/planejamento/#{node.code}")
        end
      end

      goals.sort_by { it.code[/\d+/].to_i } + [ Cut.new(code: nil, title: nil, count: portfolio.by_goal.fetch("", []).size, hours: nil, path: nil) ]
    end

    # The board with a stage marked, scrolled to its column, or to the row below for em-espera and descartada.
    def self.stage_path(status)
      "#{BOARD}&etapa=#{status}##{status.in?(Opportunity::LATERALS) ? Board::LATERALS_ANCHOR : "etapa-#{status}"}"
    end

    private
      def portfolio
        @portfolio ||= Portfolio.new
      end

      def counts
        @counts ||= portfolio.overview
      end

      def flow
        Opportunity::STATUSES - Opportunity::LATERALS
      end
  end
end
