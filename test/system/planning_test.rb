require "application_system_test_case"

# Planejamento and a goal's page in a real browser on the bakery (spec/04 §4, K-01, E-08, L-05; the owner's picks F of
# `planejamento` and B of `goal`): the four chained columns side by side, a click opening the next one, the chosen
# deliverable's tasks and own files, Fora do plano below, the goal's tabs, axe in both themes, and the columns stacked
# on a phone.
class PlanningTest < ApplicationSystemTestCase
  include TaskTestHelper

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens Planejamento from the sidebar with four columns side by side and Fora do plano below" do
    within("aside") { click_link "Planejamento" }

    assert_selector "h1", text: "Planejamento"
    assert_current_path "/planejamento"
    goals, projects, deliverables, tasks = %w[ goals projects deliverables tasks ].map { find("[data-column=#{it}]").rect }
    [ [ goals, projects ], [ projects, deliverables ], [ deliverables, tasks ] ].each do |left, right|
      assert_operator left.x + left.width, :<=, right.x, "the columns sit side by side, left to right"
      assert_in_delta left.y, right.y, 1
    end
    assert_operator [ goals, projects, deliverables, tasks ].map { it.y + it.height }.max, :<=, find("[data-outside-plan]").rect.y
    within("[data-column=tasks]") { assert_selector "h2", text: "FORNO MISTO INSTALADO · PROJ-91.3" }
  end

  test "opens the next column with each click, down to a deliverable's tasks and own files (L-05)" do
    visit planning_path

    within("[data-column=goals]") { click_link "Parceria com produtores locais" }
    within("[data-column=projects]") { assert_selector "a[aria-current=true]", text: "Acordos com produtores" }

    within("[data-column=goals]") { click_link "Primeiro ponto sem sustos" }
    until_visited("/planejamento/PROJ-91") { within("[data-column=projects]") { click_link "Reforma da loja" } }
    within("[data-column=deliverables]") { click_link "Planta da reforma aprovada" }

    assert_current_path "/planejamento/PROJ-91.1"
    within "[data-column=tasks]" do
      assert_selector "h2", text: "PLANTA DA REFORMA APROVADA · PROJ-91.1"
      assert_text "Nenhuma tarefa neste entregável ainda."
      assert_no_selector "[data-file]", visible: true

      find("summary", text: "1 arquivo deste entregável").click
      assert_selector "[data-file]", count: 1
      assert_selector "[data-file=SRC-0902]", text: "Planta da reforma"
    end

    within("[data-column=deliverables]") { click_link "Abrir objetivo" }
    assert_selector "h1", text: "GOAL-91 · Primeiro ponto sem sustos"
  end

  test "switches the goal's page between its tabs" do
    visit goal_path("GOAL-91")

    within("[data-goal-numbers]") { assert_text "31%" and assert_text "35%" }
    assert_selector "[data-goal-why]", text: "vem de PROJ-92"

    click_link "Projetos"
    assert_selector "[data-goal-tabs] a.tab-active", text: "Projetos"
    within("[data-deliverable='PROJ-91.1']") do
      find("summary", text: "1 arquivo").click
      assert_selector "[data-file=SRC-0902]"
    end

    click_link "Decisões e conquistas"
    assert_selector "[data-goal-decisions]"
    assert_selector "[data-goal-wins]"

    click_link "Exportar"
    assert_selector "[data-goal-export] [data-export-folder]", text: "a pasta geral das exportações"

    click_link "← Planejamento"
    assert_selector "h1", text: "Planejamento"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Planejamento and a goal's tabs in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      [ planning_path, "/planejamento/PROJ-92", goal_path("GOAL-91"), goal_path("GOAL-91", aba: "projetos") ].each do |path|
        visit path
        assert_selector "h1", count: 1
        assert_no_axe_violations
      end
    end
  end
end

# Planejamento at a phone's width (E-21): the columns stack, one under the other, in the tree's order.
class PlanningMobileTest < MobileSystemTestCase
  include TaskTestHelper

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "stacks the columns in the tree's order" do
    visit planning_path

    rects = %w[ goals projects deliverables tasks ].map { find("[data-column=#{it}]").rect }
    rects.each_cons(2) { |above, below| assert_operator above.y + above.height, :<=, below.y }
    assert_no_axe_violations
  end
end
