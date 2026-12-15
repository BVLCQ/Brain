require "test_helper"

# The hours a month the owner's active processes take, by area (Brain 2's Visão geral and Áreas): executions × duration
# × executors, computed by each process, summed here.
class Processes::OverviewTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "sums the active processes' hours a month by area" do
    overview = Processes::Overview.new

    assert_equal [ [ "financeiro", 1, 6.0 ], [ "producao", 1, 21.0 ] ], overview.by_area.map { it.to_h.values_at(:area, :processes, :hours_per_month) }
    assert_equal 27.0, overview.hours_per_month
  end

  test "leaves a retired process out" do
    acting_as(:owner) { processes_processes(:caixa).retire(reason: "o contador assumiu") }

    assert_equal %w[ producao ], Processes::Overview.new.by_area.map(&:area)
    assert_equal 21.0, Processes::Overview.new.hours_per_month
  end

  test "counts a process whose hours are unknown, adding nothing for it" do
    acting_as(:owner) { Processes::Process.add(title: "Contar o estoque", area: "producao", recurrence: "semanal") }

    assert_equal [ "producao", 2, 21.0 ], Processes::Overview.new.by_area.last.to_h.values_at(:area, :processes, :hours_per_month)
  end
end
