require "test_helper"

# Portfólio's read models (spec/04 §4, P2-13; the owner's picks A of `portfolio`, A of `oportunidades`, D of `matriz`,
# B of `areas` and A of `oportunidade`): what each tab and an opportunity's page show, on the public extension API only,
# with the `processes` parts only while that extension is on.
class Opportunities::PortfolioPageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    @encomendas, @levain = opportunities_opportunities(:encomendas), opportunities_opportunities(:levain_automatico)
  end

  test "answers the page for nil, an opportunity's page for its code in any form, and nothing for anything else" do
    assert_instance_of Opportunities::PortfolioPage, Opportunities::PortfolioPage.call(nil)
    assert_equal "OPP-0092", Opportunities::PortfolioPage.call("opp-92").code
    assert_nil Opportunities::PortfolioPage.call("OPP-0404")
    assert_nil Opportunities::PortfolioPage.call("matriz")
    assert_nil Opportunities::PortfolioPage.call("PROC-0091")
  end

  test "opens Visão geral unless the tab is one of its own, and lists Processos only while processes is on" do
    acting_as(:owner) { extensions(:processes).turn_off }
    page = Opportunities::PortfolioPage.new

    assert_equal %w[ visao matriz visao ], [ page.tab(nil), page.tab("matriz"), page.tab("<script>") ]
    assert_equal %w[ visao oportunidades matriz mapa areas ], page.tabs.map(&:first)

    acting_as(:owner) { extensions(:processes).turn_on }
    assert_equal [ "processos", "/portfolio/processos" ], Opportunities::PortfolioPage.new.tabs.third
  end

  test "counts the overview's numbers, each opening what it counts, the processes' only while processes is on" do
    acting_as(:owner) { extensions(:processes).turn_off }
    overview = Opportunities::PortfolioPage.new.overview

    assert_equal [ [ :opportunities, 2 ], [ :prioritized, 1 ], [ :gain_hours, 0.0 ] ], overview.numbers.map { [ it.key, it.value ] }
    assert_equal "/portfolio?aba=oportunidades&etapa=priorizada#etapa-priorizada", overview.numbers.second.path
    assert_empty overview.by_process

    acting_as(:owner) { extensions(:processes).turn_on }
    overview = Opportunities::PortfolioPage.new.overview
    assert_equal [ [ :processes, 2 ], [ :hours_per_month, 27.0 ] ], overview.numbers.last(2).map { [ it.key, it.value ] }
    assert_equal [ [ "PROC-0091", 1, 21.0 ], [ "PROC-0092", 0, 6.0 ] ], overview.by_process.map { it.to_h.values_at(:code, :count, :hours) }
  end

  test "runs the funnel through the seven stages of the flow, the laterals apart, each landing on the board" do
    acting_as(:owner) { @encomendas.change_status("em-espera", reason: "depois do Natal") }
    overview = Opportunities::PortfolioPage.new.overview

    assert_equal Opportunities::Opportunity::STATUSES - Opportunities::Opportunity::LATERALS, overview.funnel.map(&:status)
    assert_equal [ [ "em-espera", 1 ], [ "descartada", 0 ] ], overview.laterals.map { [ it.status, it.count ] }
    assert_equal "/portfolio?aba=oportunidades&etapa=em-espera#fora-do-fluxo", overview.laterals.first.path
    assert_equal 1, overview.funnel_max
  end

  test "cuts by every area with the hours its opportunities would save, and by goal with those aiming at none" do
    acting_as(:owner) { @levain.revise(goal: "GOAL-91", hours_saved: 4.5) }
    overview = Opportunities::PortfolioPage.new.overview

    assert_equal({ "producao" => [ 1, 4.5 ], "atendimento" => [ 1, 0.0 ], "financeiro" => [ 0, 0.0 ] },
      overview.by_area.to_h { [ it.code, [ it.count, it.hours ] ] })
    assert_equal "/portfolio?aba=oportunidades&area=producao", overview.by_area.find { it.code == "producao" }.path
    assert_equal [ [ "GOAL-91", "Primeiro ponto sem sustos", 1 ], [ nil, nil, 1 ] ], overview.by_goal.map { it.to_h.values_at(:code, :title, :count) }
  end

  test "lays the board out by stage, marks the funnel's stage and filters by an area it knows" do
    board = Opportunities::PortfolioPage.new.board(stage: "priorizada", area: "producao")

    assert_equal [ "Produção", "producao" ], [ board.area.name, board.area.slug ]
    assert_equal [ [ "priorizada", [ "OPP-0092" ], true ] ], board.columns.select { it.opportunities.any? }.map { [ it.status, it.opportunities.map(&:code), it.marked ] }
    assert_equal 7, board.columns.size

    board = Opportunities::PortfolioPage.new.board(stage: "nenhum", area: "confeitaria")
    assert_nil board.area
    assert_nil board.stage
    assert_equal %w[ OPP-0091 OPP-0092 ], board.columns.flat_map(&:opportunities).map(&:code)
  end

  test "keeps em-espera and descartada in the row below with the reason of their last move" do
    acting_as(:owner) do
      @encomendas.change_status("em-espera", reason: "depois do Natal")
      @encomendas.change_status("descartada", reason: "o balcão resolveu com um caderno")
    end
    board = Opportunities::PortfolioPage.new.board(stage: "descartada")

    assert_equal [ [ "OPP-0091", "o balcão resolveu com um caderno" ] ], board.laterals.map { [ it.opportunity.code, it.reason ] }
    assert board.laterals_marked?
    assert board.columns.none? { it.opportunities.include?(@encomendas) }
  end

  test "places each scored open opportunity at its impact and ease, and picks the one waiting for the owner" do
    matrix = Opportunities::PortfolioPage.new.matrix

    assert_equal [ 5, 4, 3, 2, 1 ], matrix.rows.map { it.first.impact }
    assert_equal [ 1, 2, 3, 4, 5 ], matrix.rows.first.map(&:ease)
    assert_equal [ [ 3, 5, "quick_win", [ "OPP-0092" ] ] ], matrix.rows.flatten.select { it.opportunities.any? }.map { [ it.impact, it.ease, it.quadrant, it.opportunities.map(&:code) ] }
    assert_equal({ "quick_win" => [ 5, 5 ], "bet" => [ 5, 1 ], "later" => [ 1, 5 ], "avoid" => [ 1, 1 ] }, matrix.rows.flatten.select(&:corner).to_h { [ it.corner, [ it.impact, it.ease ] ] })
    assert_equal [ "OPP-0091" ], matrix.unscored.map(&:code)
    assert_equal "OPP-0091", matrix.selected.code, "the first open one whose ICE waits for the owner"
    assert_equal "OPP-0092", Opportunities::PortfolioPage.new.matrix(selected: "opp-92").selected.code
    assert_equal "OPP-0091", Opportunities::PortfolioPage.new.matrix(selected: "OPP-0404").selected.code
  end

  test "leaves the closed ones out of the plane" do
    acting_as(:owner) { @levain.change_status("descartada", reason: "o forno novo lembra sozinho") }
    matrix = Opportunities::PortfolioPage.new.matrix

    assert matrix.rows.flatten.all? { it.opportunities.empty? }
    assert_equal [ "OPP-0091" ], [ matrix.selected.code ]
  end

  test "gives every area a card with its active processes, while processes is on, and its opportunities" do
    acting_as(:owner) { extensions(:processes).turn_off }
    cards = Opportunities::PortfolioPage.new.areas.cards
    assert_equal [ [ "producao", [], [ "OPP-0092" ] ] ], cards.select { it.slug == "producao" }.map { [ it.slug, it.processes, it.opportunities.map(&:code) ] }

    acting_as(:owner) do
      extensions(:processes).turn_on
      processes_processes(:caixa).retire(reason: "o contador faz")
    end
    cards = Opportunities::PortfolioPage.new.areas.cards.index_by(&:slug)
    assert_equal [ "PROC-0091" ], cards["producao"].processes.map { it["code"] }
    assert_empty cards["financeiro"].processes, "a retired process is not counted"
    assert_equal "/configuracoes/perfil?aba=areas", Opportunities::AreaCards::EDITOR_PATH
  end

  test "shows an opportunity's page: its area, people by name, ICE against the rubric and quadrant, and its history" do
    acting_as(:owner) { extensions(:processes).turn_off }
    page = Opportunities::PortfolioPage.call("OPP-0092")

    assert_equal [ "Produção", "quick_win" ], [ page.area_name, page.quadrant ]
    assert_equal [ [ "Impacto", 3 ], [ "Confiança", 4 ], [ "Facilidade", 5 ] ], page.axes.map { [ it.name, it.score ] }
    assert page.axes.all? { it.label.start_with?("#{it.score} · ") }
    assert_nil page.process, "the process shows only while processes is on"
    assert_nil page.goal

    acting_as(:owner) do
      extensions(:processes).turn_on
      @encomendas.change_status("em-espera", reason: "depois do Natal")
    end
    assert_equal "Alimentar o levain", Opportunities::PortfolioPage.call("OPP-0092").process["title"]

    page = Opportunities::PortfolioPage.call("OPP-0091")
    assert_equal [ [ "marina-demo", people(:marina_demo).name ] ], page.people.map { [ it.code, it.title ] }
    assert_equal "depois do Natal", page.reason
    assert_equal [ [ "status_changed", "Triagem → Em espera", "owner", "declarado" ] ], page.history.map { it.to_h.values_at(:verb, :detail, :who, :prov) }
  end

  test "says where a promoted opportunity lives in the plan" do
    acting_as(:owner) { @levain.promote(goal: "GOAL-91", reason: "vale um projeto") }
    page = Opportunities::PortfolioPage.call("OPP-0092")

    assert_equal "project", @levain.reload.promoted_level
    assert_equal @levain.project_code, page.promoted_into.code
    assert_equal "GOAL-91", page.goal.code
    assert_equal [ "promoted", @levain.project_code ], page.history.first.to_h.values_at(:verb, :detail)
  end

  test "lists on a goal's tab the opportunities aiming at it or promoted into it" do
    acting_as(:owner) { @levain.revise(goal: "GOAL-91") }

    assert_equal [ "OPP-0092" ], Opportunities::GoalTab.call("GOAL-91").map(&:code)
    assert_empty Opportunities::GoalTab.call("GOAL-92")
  end

  # The goals are read together however many opportunities aim at them (Planning.nodes, one query per level).
  test "reads every tab in the same number of queries however many opportunities and goals there are" do
    acting_as(:owner) do
      extensions(:processes).turn_on
      @levain.revise(goal: "GOAL-91")
      @encomendas.change_status("em-espera", reason: "depois do Natal")
    end
    before = queries_per_tab

    acting_as(:owner) do
      %w[ GOAL-91 GOAL-92 GOAL-93 ].each_with_index do |goal, index|
        opportunity = Opportunities::Opportunity.add(title: "Ideia #{index}", area: "producao", goal:, process: "PROC-0091")
        opportunity.change_status("em-espera", reason: "depois")
      end
    end

    assert_equal before, queries_per_tab
  end

  private
    def queries_per_tab
      page = Opportunities::PortfolioPage.new
      ActiveRecord::Base.uncached do
        {
          overview: queries_in { page.overview.then { [ it.numbers, it.funnel, it.laterals, it.by_process, it.by_area, it.by_goal ] } },
          board: queries_in { page.board.then { [ it.columns, it.laterals.map(&:reason) ] } },
          matrix: queries_in { page.matrix.then { [ it.rows, it.unscored, it.selected ] } },
          map: queries_in { page.map.areas },
          areas: queries_in { page.areas.cards }
        }
      end
    end
end
