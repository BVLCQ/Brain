module Opportunities
  # Portfólio › Mapa (K-02): how the owner's areas, processes, opportunities and goals connect. Each area holds its
  # opportunities, each with the goal it aims at; while `processes` is on, the area also holds its active processes,
  # each naming the opportunities that would improve it, and each opportunity names its process (spec/11 §5.2).
  #
  # An opportunity may improve a process of another area. The map draws each one once: under its process while that one is
  # active, wherever it is, and else in its own area with no process. The page and the file (MapExport) both read that here.
  class Map
    AreaNode = Data.define(:slug, :name, :processes, :opportunities) do
      # Its own with no active process, and its own drawn under a process of another area.
      def loose = opportunities.reject(&:process)
      def elsewhere = opportunities.select { |item| item.process && processes.none? { it.id == item.process } }
    end

    ProcessNode = Data.define(:id, :title, :hours_per_month, :opportunities)
    # `process` is the active one it would improve, and `area` the name of its own.
    OpportunityNode = Data.define(:id, :title, :status, :area, :process, :process_title, :goal, :goal_title, :score, :ice_suggested, :hours_saved) do
      def discarded? = status == "descartada"
    end

    def areas = @areas ||= read_areas

    # An opportunity of the map by its code, whichever area it is of.
    def opportunity(code) = opportunities.fetch(code)

    def processes_on?
      @processes_on = Brain::Extensions.on?(Opportunity::PROCESSES) if @processes_on.nil?
      @processes_on
    end

    # How many processes the map leaves out: no longer done.
    def retired_processes = all_processes.count { !active?(it) }

    private
      def read_areas
        all = Opportunity.order(:code).to_a
        @goals = Brain::Extensions::Planning.nodes(all.map(&:goal_code))
        @active = all_processes.select { active?(it) }.index_by { it["code"] }
        own, under, processes = all.group_by(&:area_slug), all.group_by(&:process_code), @active.values.group_by { it["area_slug"] }

        Brain::Extensions::Areas.all.map do |area|
          AreaNode.new(slug: area.slug, name: area.name, processes: processes.fetch(area.slug, []).map { process_of(it, under) },
            opportunities: own.fetch(area.slug, []).map { item_of(it, area) })
        end
      end

      def opportunities = @opportunities ||= areas.flat_map(&:opportunities).index_by(&:id)

      # None while `processes` is off.
      def all_processes = @all_processes ||= Brain::Extensions.records(Portfolio::PROCESSES)
      def active?(process) = process["status"] == "ativo"

      def process_of(process, under)
        ProcessNode.new(id: process["code"], title: process["title"], hours_per_month: process["hours_per_month"],
          opportunities: under.fetch(process["code"], []).map(&:code))
      end

      # The goals are read together, however many opportunities aim at them.
      def item_of(opportunity, area)
        goal, process = @goals[opportunity.goal_code], @active[opportunity.process_code]

        OpportunityNode.new(id: opportunity.code, title: opportunity.title, status: opportunity.status, area: area.name,
          process: process&.fetch("code"), process_title: process&.fetch("title"), goal: goal&.code, goal_title: goal&.title, score: opportunity.score, ice_suggested: opportunity.ice_suggested, hours_saved: opportunity.hours_saved)
      end
  end
end
