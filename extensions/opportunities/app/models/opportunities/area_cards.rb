module Opportunities
  # Portfólio › Áreas (O-01; the owner's pick B of `areas`, "Um cartão por área"): every area with its numbers, how many
  # active processes (while `processes` is on) and how many opportunities it holds, and their names. Areas are the Core's
  # and have one editor, Configurações › Perfil › Áreas, which this tab links to; nothing is edited here.
  class AreaCards
    Card = Data.define(:slug, :name, :processes, :opportunities)

    # The one editor of areas (O-01, spec/04 §4).
    EDITOR_PATH = "/configuracoes/perfil?aba=areas"

    def initialize(processes_on:)
      @processes_on = processes_on
    end

    def processes_on?
      @processes_on
    end

    def cards
      opportunities = Opportunity.order(:code).to_a.group_by(&:area_slug)
      processes = processes_on? ? Brain::Extensions.records(Portfolio::PROCESSES).select { it["status"] == "ativo" }.group_by { it["area_slug"] } : {}

      Brain::Extensions::Areas.all.map do |area|
        Card.new(slug: area.slug, name: area.name, processes: processes.fetch(area.slug, []), opportunities: opportunities.fetch(area.slug, []))
      end
    end
  end
end
