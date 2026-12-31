require "application_system_test_case"

# Planejamento's writes in a real browser (P3-09; D-04, K-01, E-01, E-02): a structural change opens its form, then the
# structural gate over it, which shows the diff and asks a reason; Esc cancels and writes nothing; ⌘↵ applies it. A
# deliverable is marked done with its key. Each key does what clicking its control does, and the forms and the gate
# pass axe in both themes.
class PlanningWritesSystemTest < ApplicationSystemTestCase
  include TaskTestHelper

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "edits a project through its form and the structural gate, by keyboard, and Esc writes nothing" do
    visit "/planejamento/PROJ-93"
    focus_page
    press "r"

    within("dialog#form-dialog[open]") do
      assert_selector "h2", text: "Editar PROJ-93"
      select "congelado", from: "Status"
      press_submit
    end

    within("dialog#gate-dialog[open]") do
      assert_selector "[data-gate-preview]", text: "PROJ-93 editado · status: ativo → congelado"
      assert_field "Motivo (obrigatório)", with: ""
      send_keys :escape
    end
    assert_current_path "/planejamento/PROJ-93"
    assert_no_selector "dialog[open]"
    assert_equal "ativo", projects(:acordos).reload.status

    # A fresh load: Turbo's preview of the form it cached would take the choice, and the page it fetches put it back.
    visit edit_plan_project_path("PROJ-93")
    within("dialog#form-dialog[open]") do
      select "congelado", from: "Status"
      press_submit
    end
    within("dialog#gate-dialog[open]") do
      fill_in "Motivo (obrigatório)", with: "os produtores pediram para esperar a safra"
      until_read
      press_submit
    end

    assert_selector "#toasts", text: "PROJ-93 atualizado."
    assert_equal "congelado", projects(:acordos).reload.status
    assert_equal "os produtores pediram para esperar a safra", PlanChange.last.reason
    within("[data-plan-history]") { assert_selector "[data-change=PROJ-93] [data-change-diff]", text: "status: ativo → congelado" }
  end

  test "adds a goal by mouse, the gate showing its fields before it is made" do
    visit planning_path
    click_link "Novo objetivo"

    within("dialog#form-dialog[open]") do
      fill_in "Título", with: "Encomendas para festas"
      fill_in "Horizonte", with: "30/06/2027"
      click_button "Criar objetivo"
    end
    within("dialog#gate-dialog[open]") do
      assert_selector "[data-gate-preview]", text: "novo objetivo: “Encomendas para festas”\nhorizonte: 30/06/2027"
      fill_in "Motivo (obrigatório)", with: "as festas pagam o forno novo"
      click_button "Aplicar mudança"
    end

    assert_selector "h1", text: /GOAL-\d+ · Encomendas para festas/
    assert_selector "[data-plan-history] [data-change-diff]", text: /objetivo criado: Encomendas para festas/
  end

  test "marks the chosen deliverable done with d, as its button does" do
    visit "/planejamento/PROJ-93.1"
    focus_page
    press "d"

    assert_selector "#toasts", text: "PROJ-93.1 agora está feito."
    assert_equal "feito", deliverables(:contratos).reload.state
    within("[data-deliverable-actions='PROJ-93.1']") { click_button "Reabrir" }
    assert_selector "#toasts", text: "PROJ-93.1 agora está em andamento."
  end

  test "says a goal with history cannot be removed, before asking any reason" do
    visit goal_path("GOAL-91")
    focus_page
    press "x"

    assert_selector "#toasts .alert-error", text: /GOAL-91 tem histórico/
    assert_no_selector "dialog#gate-dialog[open]"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the forms and the structural gate in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      [ new_goal_path, edit_goal_path("GOAL-92"), new_goal_project_path("GOAL-92"), edit_plan_project_path("PROJ-93"),
        edit_deliverable_path("PROJ-93.1"), edit_deliverable_state_path("PROJ-93.1"), new_progress_declaration_path("GOAL-91") ].each do |path|
        visit path
        assert_selector "dialog#form-dialog[open]"
        assert_no_axe_violations
      end

      visit goal_path("GOAL-92")
      find("[data-command=goal-close]").click
      assert_selector "dialog#gate-dialog[open] [data-gate-preview]", text: "status: ativo → finalizado"
      assert_no_axe_violations
    end
  end

  private
    def focus_page
      find("main h1").click
    end

    def press(key)
      page.driver.browser.action.send_keys(key).perform
    end

    # ⌘↵ or Ctrl+↵: every dialog takes both.
    def press_submit
      page.driver.browser.action.key_down(:control).send_keys(:enter).key_up(:control).perform
    end
end
