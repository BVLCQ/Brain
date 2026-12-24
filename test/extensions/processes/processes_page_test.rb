require "test_helper"

# Portfólio › Processos and a process's page (spec/04 §4, P2-13; the owner's pick C of `processos`): the active
# processes, the most hours a month first, the chosen one in full with its people by name and the formula of its hours,
# and its history, on the public extension API only.
class Processes::ProcessesPageTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  setup do
    acting_as(:owner) { extensions(:processes).turn_on }
  end

  test "answers the page for nil, a process's page for its code in any form, and nothing for anything else" do
    assert_instance_of Processes::ProcessesPage, Processes::ProcessesPage.call(nil)
    assert_equal "PROC-0091", Processes::ProcessesPage.call("proc-91").code
    assert_nil Processes::ProcessesPage.call("PROC-0404")
    assert_nil Processes::ProcessesPage.call("OPP-0091")
  end

  test "lists Portfólio's other tabs only while opportunities is on" do
    acting_as(:owner) { extensions(:opportunities).turn_off }
    assert_equal [ [ "processos", "/portfolio/processos" ] ], Processes::ProcessesPage.new.tabs

    acting_as(:owner) { extensions(:opportunities).turn_on }
    assert_equal %w[ visao oportunidades processos matriz mapa areas ], Processes::ProcessesPage.new.tabs.map(&:first)
  end

  test "orders the active processes by the hours they take, an unknown one last, and scales the bars to the longest" do
    acting_as(:owner) { Processes::Process.add(title: "Limpar a vitrine", area: "atendimento") }
    page = Processes::ProcessesPage.new

    assert_equal [ [ "PROC-0091", 21.0 ], [ "PROC-0092", 6.0 ], [ page.processes.last.code, nil ] ], page.processes.map { [ it.code, it.hours_per_month ] }
    assert_equal [ 27.0, 21.0 ], [ page.hours_per_month, page.most_hours ]

    acting_as(:owner) { processes_processes(:caixa).retire(reason: "o contador faz") }
    assert_not_includes Processes::ProcessesPage.new.processes.map(&:code), "PROC-0092"
  end

  test "opens the chosen process beside the bars, the first with none, and nothing when there is none" do
    page = Processes::ProcessesPage.new

    assert_equal "PROC-0092", page.selected("proc-92").code
    assert_equal "PROC-0091", page.selected(nil).code
    assert_equal "PROC-0091", page.selected("PROC-0404").code

    acting_as(:owner) { Processes::Process.find_each { it.retire(reason: "fim") } }
    assert_nil Processes::ProcessesPage.new.selected(nil)
  end

  test "shows a process's people by name, how many run it and its history" do
    page = Processes::ProcessesPage.call("PROC-0091")

    assert_equal "Produção", page.area_name
    assert_equal people(:heitor_demo).name, page.owner
    assert_equal [ people(:heitor_demo).name, people(:marina_demo).name ], page.executors
    assert_equal [ 2, 21, 30 ], [ page.executor_count, page.runs_per_month, page.duration_minutes ]
    assert_equal 1, Processes::ProcessesPage.call("PROC-0092").executor_count, "nobody named still counts one"

    acting_as(:owner) { processes_processes(:levain).revise(duration: "45m", maturity: 3) }
    assert_equal [ [ "revised", "Duração, Maturidade", "owner" ] ], Processes::ProcessesPage.call("PROC-0091").history.map { it.to_h.values_at(:verb, :detail, :who) }
  end

  test "reads the bars and the chosen process in the same number of queries however many processes there are" do
    before = queries

    acting_as(:owner) { 3.times { Processes::Process.add(title: "Rotina #{it}", area: "producao", owner: "marina-demo", recurrence: "semanal", duration: "1h") } }

    assert_equal before, queries
  end

  private
    def queries
      ActiveRecord::Base.uncached do
        queries_in do
          page = Processes::ProcessesPage.new
          [ page.processes, page.area_names, page.names, page.selected(nil).then { [ it.owner, it.executors, it.area_name ] } ]
        end
      end
    end
end
