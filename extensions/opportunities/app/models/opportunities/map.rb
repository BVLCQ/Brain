module Opportunities
  # Portfólio › Mapa (K-02): how the owner's areas, processes, opportunities and goals connect. Each area holds its
  # opportunities, each with the goal it aims at; while `processes` is on, the area also holds its active processes,
  # each naming the opportunities that would improve it, and each opportunity names its process (spec/11 §5.2).
  class Map
    AreaNode = Data.define(:slug, :name, :processes, :opportunities)
    ProcessNode = Data.define(:id, :title, :hours_per_month, :opportunities)
    OpportunityNode = Data.define(:id, :title, :status, :process, :goal, :goal_title)

    def areas
      all = Opportunity.order(:code).to_a
      @goals = Brain::Extensions::Planning.nodes(all.map(&:goal_code))
      opportunities = all.group_by(&:area_slug)
      processes = processes_on? ? Brain::Extensions.records(Portfolio::PROCESSES).select { it["status"] == "ativo" }.group_by { it["area_slug"] } : {}

      Brain::Extensions::Areas.all.map do |area|
        own = opportunities.fetch(area.slug, [])
        AreaNode.new(slug: area.slug, name: area.name, processes: processes.fetch(area.slug, []).map { process_of(it, own) }, opportunities: own.map { item_of(it) })
      end
    end

    private
      def processes_on?
        @processes_on = Brain::Extensions.on?(Opportunity::PROCESSES) if @processes_on.nil?
        @processes_on
      end

      def process_of(process, opportunities)
        ProcessNode.new(id: process["code"], title: process["title"], hours_per_month: process["hours_per_month"],
          opportunities: opportunities.select { it.process_code == process["code"] }.map(&:code))
      end

      # The goals are read together, however many opportunities aim at them.
      def item_of(opportunity)
        goal = @goals[opportunity.goal_code]

        OpportunityNode.new(id: opportunity.code, title: opportunity.title, status: opportunity.status, process: (opportunity.process_code if processes_on?),
          goal: goal&.code, goal_title: goal&.title)
      end
  end
end
