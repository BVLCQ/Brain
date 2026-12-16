module Opportunities
  # Portfólio › Oportunidades (spec/04 §4; the owner's pick A of `oportunidades`, "Quadro com faixa lateral"): the seven
  # stages of the flow side by side, and em-espera and descartada in a row below with the reason each was set aside.
  # `area` filters the board by an area; `stage` marks a stage's column, where the overview's funnel lands. Each card
  # shows its ICE, the suggested one apart (U15), and, while `processes` is on, the process it would improve.
  class Board
    Column = Data.define(:status, :opportunities, :marked)
    Lateral = Data.define(:opportunity, :reason)

    LATERALS_ANCHOR = "fora-do-fluxo"

    attr_reader :stage

    def initialize(stage: nil, area: nil, processes_on: false)
      @stage = stage.to_s.presence_in(Opportunity::STATUSES)
      @area = area.to_s.presence
      @processes_on = processes_on
    end

    def processes_on?
      @processes_on
    end

    # Whether there is any opportunity at all, filter aside.
    def any?
      all.any?
    end

    # The area the board is filtered by, or nil.
    def area
      Brain::Extensions::Areas::Area.new(slug: @area, name: area_names[@area]) if area_names.key?(@area)
    end

    def area_names
      @area_names ||= Brain::Extensions::Areas.all.to_h { [ it.slug, it.name ] }
    end

    def columns
      (Opportunity::STATUSES - Opportunity::LATERALS).map do |status|
        Column.new(status:, opportunities: shown.select { it.status == status }, marked: status == stage)
      end
    end

    # Em-espera and descartada, each with the reason its last move there gave, Brain's or Brain 2's.
    def laterals
      @laterals ||= begin
        aside = shown.select { it.status.in?(Opportunity::LATERALS) }
        ActiveRecord::Associations::Preloader.new(records: aside, associations: :events).call
        aside.map { Lateral.new(opportunity: it, reason: Opportunity::Page.reason_in(it.events)) }
      end
    end

    def laterals_marked?
      stage.in?(Opportunity::LATERALS)
    end

    private
      def all
        @all ||= Opportunity.order(:code).to_a
      end

      def shown
        area ? all.select { it.area_slug == area.slug } : all
      end
  end
end
