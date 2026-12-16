module Opportunities
  # Portfólio, the page the Core serves at `/portfolio` while this extension is on (spec/04 §4, P2-13): its tabs, at
  # `?aba=`, and an opportunity's own page at `/portfolio/OPP-0012`, in any form of the code. Each tab is one of this
  # extension's read models, built only when the tab opens; Processos is the `processes` extension's own page, beside
  # them at `/portfolio/processos`. Read-only until P3-11 brings the writes.
  class PortfolioPage
    TABS = %w[ visao oportunidades matriz mapa areas ].freeze
    PROCESSES = Opportunity::PROCESSES
    PROCESSES_PATH = "/portfolio/processos"

    # What the Core's `with` asks: the page itself for nil, an opportunity's page for its code, and nil for anything
    # else, which the Core answers with a 404.
    def self.call(id)
      if id.nil?
        new
      elsif (code = Brain::Extensions.code(id)) && (opportunity = Opportunity.find_by(code:))
        Opportunity::Page.new(opportunity)
      end
    end

    # The tab an `aba` names, Visão geral when it names none.
    def tab(value)
      value.to_s.presence_in(TABS) || TABS.first
    end

    # The tabs in the order the owner's pick draws them, Processos only while `processes` is on: each its key and path.
    def tabs
      [ [ "visao", "/portfolio" ], [ "oportunidades", "/portfolio?aba=oportunidades" ],
        *([ [ "processos", PROCESSES_PATH ] ] if processes_on?), [ "matriz", "/portfolio?aba=matriz" ], [ "mapa", "/portfolio?aba=mapa" ],
        [ "areas", "/portfolio?aba=areas" ] ]
    end

    def processes_on?
      @processes_on = Brain::Extensions.on?(PROCESSES) if @processes_on.nil?
      @processes_on
    end

    def overview
      Overview.new(processes_on: processes_on?)
    end

    def board(stage: nil, area: nil)
      Board.new(stage:, area:, processes_on: processes_on?)
    end

    def matrix(selected: nil)
      Matrix.new(selected:)
    end

    def map
      Map.new
    end

    def areas
      AreaCards.new(processes_on: processes_on?)
    end
  end
end
