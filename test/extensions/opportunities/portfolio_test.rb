require "test_helper"

# The portfolio's screens as the `opportunities` extension serves them (K-02, N-02; Brain 2's portfolio.build and the
# panel's Visão geral, Matriz and Mapa), on the public extension API only. What `processes` adds shows only while it
# is on.
class Opportunities::PortfolioTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "sums up the portfolio, the processes' hours only while processes is on" do
    acting_as(:owner) { extensions(:processes).turn_off }
    assert_equal({ opportunities: 2, prioritized: 1, gain_hours: 0.0 }, Opportunities::Portfolio.new.overview)

    acting_as(:owner) { extensions(:processes).turn_on }
    assert_equal({ opportunities: 2, prioritized: 1, gain_hours: 0.0, processes: 2, hours_per_month: 27.0 }, Opportunities::Portfolio.new.overview)
  end

  test "counts the funnel in Brain 2's stage order" do
    funnel = Opportunities::Portfolio.new.funnel

    assert_equal Opportunities::Portfolio::FUNNEL_ORDER, funnel.keys
    assert_equal({ "triagem" => 1, "priorizada" => 1 }, funnel.select { |_, count| count.positive? })
  end

  test "groups the opportunities by area and by goal, those with no goal under an empty key" do
    portfolio = Opportunities::Portfolio.new

    assert_equal({ "atendimento" => %w[ OPP-0091 ], "producao" => %w[ OPP-0092 ] }, portfolio.by_area)
    assert_equal({ "" => %w[ OPP-0091 OPP-0092 ] }, portfolio.by_goal)
  end

  test "ranks by ICE score, leaving out the closed ones and those with no score" do
    acting_as(:owner) { opportunities_opportunities(:encomendas).rate(impact: 5, confidence: 4, ease: 4) }
    assert_equal %w[ OPP-0091 OPP-0092 ], Opportunities::Portfolio.new.ranking

    acting_as(:owner) { opportunities_opportunities(:encomendas).change_status("descartada", reason: "o balcão resolveu com um caderno novo") }
    assert_equal %w[ OPP-0092 ], Opportunities::Portfolio.new.ranking
  end

  test "places opportunities in the matrix, a score of 3 counting as high" do
    acting_as(:owner) { opportunities_opportunities(:encomendas).rate(impact: 2, confidence: 3, ease: 3) }
    matrix = Opportunities::Matrix.new

    assert_equal({ "ganho rápido" => %w[ OPP-0092 ], "aposta" => [], "preencher depois" => %w[ OPP-0091 ], "evitar" => [] }, matrix.quadrants)
    assert_equal Opportunities::Opportunity::Rubric.to_h, matrix.rubric

    acting_as(:owner) { opportunities_opportunities(:encomendas).rate(impact: 3, confidence: 3, ease: 2) }
    assert_equal %w[ OPP-0091 ], Opportunities::Matrix.new.quadrants["aposta"]
    acting_as(:owner) { opportunities_opportunities(:encomendas).rate(impact: 2, confidence: 3, ease: 2) }
    assert_equal %w[ OPP-0091 ], Opportunities::Matrix.new.quadrants["evitar"]
  end

  test "maps areas to opportunities and their goals, with no processes while processes is off" do
    acting_as(:owner) { extensions(:processes).turn_off }
    producao = Opportunities::Map.new.areas.find { it.slug == "producao" }

    assert_equal [ "Produção", [] ], [ producao.name, producao.processes ]
    assert_equal [ [ "OPP-0092", nil, nil ] ], producao.opportunities.map { it.to_h.values_at(:id, :process, :goal) }
    assert_equal %w[ atendimento financeiro producao ], Opportunities::Map.new.areas.map(&:slug).sort
  end

  test "maps areas to their processes and the opportunities that improve them while processes is on" do
    acting_as(:owner) do
      extensions(:processes).turn_on
      opportunities_opportunities(:levain_automatico).revise(goal: "GOAL-91")
    end
    producao = Opportunities::Map.new.areas.find { it.slug == "producao" }

    assert_equal [ [ "PROC-0091", "Alimentar o levain", 21.0, %w[ OPP-0092 ] ] ], producao.processes.map { it.to_h.values_at(:id, :title, :hours_per_month, :opportunities) }
    assert_equal [ "PROC-0091", "GOAL-91", "Primeiro ponto sem sustos" ], producao.opportunities.sole.to_h.values_at(:process, :goal, :goal_title)
  end

  test "reads the same portfolio for every presence" do
    reads = PRESENCE_CASES.keys.map { |who| acting_as(who) { [ Opportunities::Portfolio.new.to_h, Opportunities::Matrix.new.quadrants, Opportunities::Map.new.areas ] } }

    assert_equal 1, reads.uniq.size
  end
end
