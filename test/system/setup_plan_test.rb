require "application_system_test_case"

# Objetivos e projetos in a real browser (spec/08 §4, P8-04h): the tree built, approved and undone by the keyboard; what he types
# through a live refresh, a refusal, Cancelar and leaving the step; and the same editor on a phone.
module PlanTreeSteps
  extend ActiveSupport::Concern

  included do
    setup do
      reduce_motion
      visit dev_session_path
      assert_selector "h1", text: "Início"
      page.execute_script("sessionStorage.clear()")
      visit "/configuracao/planejamento"
      assert_selector "h1", text: "Objetivos e projetos"
      choose "Fazer à mão"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def typed = page.evaluate_script("[...document.querySelectorAll('#tree [data-field=title]')].map((field) => field.value)")
    # The step that follows, whichever is built, or Início.
    def onward = Setup.new.then { it.after(it.find("planejamento")) }.title
    def focused = page.evaluate_script("document.activeElement.getAttribute('aria-label')")
end

class SetupPlanTest < ApplicationSystemTestCase
  include PlanTreeSteps

  test "builds the tree by the keyboard, approves it whole and takes it back with one Desfazer" do
    fill_in "Título do objetivo", with: "Encomendas para festas"
    fill_in "Título do projeto", with: "Cardápio de festas"
    fill_in "Título do entregável", with: "Tabela de preços"
    press :enter
    press "Fotos dos bolos"
    all("[data-field=title]").first.click
    press :enter
    assert_equal "Título do projeto", focused
    press "Entrega própria"
    assert_equal [ "Encomendas para festas", "Cardápio de festas", "Tabela de preços", "Fotos dos bolos", "Entrega própria", "" ], typed
    assert_no_axe_violations

    find("main h1").click
    press "n"
    assert_equal "Título do objetivo", focused
    find("main h1").click
    press "c"
    within("dialog#gate-dialog[open]") do
      assert_selector "[data-gate-preview]", text: "1 objetivo, 2 projetos, 2 entregáveis"
      assert_no_axe_violations
      fill_in "Motivo (obrigatório)", with: "o plano do ano"
      until_read
      press :control, :enter
    end

    assert_selector "#toasts", text: "No seu plano: 1 objetivo, 2 projetos e 2 entregáveis."
    assert_selector "[data-standing-plan]", text: "Encomendas para festas"
    assert_no_selector "dialog[open]"
    assert_equal [ "", "", "" ], typed
    within("#toasts") { click_button "Desfazer" }
    assert_no_selector "[data-standing-plan]", text: "Encomendas para festas"
    assert_not Goal.exists?(title: "Encomendas para festas")
  end

  test "keeps what he typed through another's write, Cancelar, a refusal and leaving the step" do
    fill_in "Título do objetivo", with: "Encomendas para festas"
    until_refreshed { acting_as(:owner) { Goal.add(title: "Domingos") } }
    assert_selector "[data-standing-plan]", text: "Domingos"
    assert_equal [ "Encomendas para festas", "", "" ], typed

    click_button "Aprovar e criar"
    assert_selector "dialog#gate-dialog[open]"
    until_refreshed { acting_as(:owner) { Goal.add(title: "Feiras") } }
    within("dialog#gate-dialog[open]") { send_keys :escape }
    assert_no_selector "dialog[open]"
    assert_equal [ "Encomendas para festas", "", "" ], typed

    fill_in "Prazo do objetivo", with: "31/02/2027"
    click_button "Aprovar e criar"
    assert_selector "[data-field=horizon][aria-invalid=true]"
    assert_equal "Prazo do objetivo", focused
    fill_in "Título do objetivo", with: "Encomendas para festas"
    assert_selector "[data-field=horizon][aria-invalid=true]"
    until_refreshed { acting_as(:owner) { Goal.add(title: "Cursos") } }
    assert_selector "[data-field=horizon][aria-invalid=true]"
    assert_no_axe_violations

    find("main h1").click
    press "v"
    assert_selector "h1", text: Setup.new.then { it.before(it.find("planejamento")) }.title
    visit "/configuracao/planejamento"
    assert_field "Título do objetivo", with: "Encomendas para festas"
    assert_field "Prazo do objetivo", with: "31/02/2027"
  end

  test "clears what was wrong with a field, and only that, once he changes it" do
    fill_in "Título do objetivo", with: "Encomendas para festas"
    fill_in "Prazo do objetivo", with: "31/02/2027"
    fill_in "Prazo do entregável", with: "um dia"
    click_button "Aprovar e criar"
    assert_selector "[data-field=horizon][aria-invalid=true].input-error"
    fill_in "Prazo do objetivo", with: "28/02/2027"
    assert_no_selector "[data-field=horizon][aria-invalid], [data-field=horizon].input-error, [data-error=horizon]"
    assert_selector "[data-line=deliverables] [data-field=due][aria-invalid=true]"
    assert_selector "[data-line=deliverables] [data-error=due]"
    fill_in "Prazo do entregável", with: "10/02/2027"
    assert_no_selector "[data-error=due]"
    assert_selector "[data-line=deliverables] [data-error=title]"
    fill_in "Título do entregável", with: "Tabela de preços"
    assert_no_selector "[data-line=deliverables] [role=alert]"
  end

  test "takes him to what was refused when it is no field's" do
    click_button "Aprovar e criar"
    assert_selector "#setup-tree [role=alert]:focus", text: "Adicione pelo menos um objetivo com título, ou pule este passo"

    fill_in "Título do objetivo", with: "Encomendas para festas"
    fill_in "Título do projeto", with: "Cardápio"
    page.execute_script("for (let line = 0; line < 50; line++) document.querySelector('[data-line=projects] > button').click()")
    page.execute_script("document.querySelectorAll('[data-line=deliverables] [data-field=title]').forEach((field, line) => { field.value = `Bolo ${line}` })")
    click_button "Aprovar e criar"
    assert_selector "[data-line=projects] [role=alert]:focus", text: "Cabem 50 entregáveis por projeto aqui"
  end

  test "goes on by ⌘↵ from a field, and takes a line away with what is under it" do
    fill_in "Título do projeto", with: "Cardápio"
    click_button "Tirar o projeto e o que há nele"
    assert_equal "+ Projeto", page.evaluate_script("document.activeElement.innerText").squish
    fill_in "Título do objetivo", with: "Encomendas para festas"
    press :control, :enter
    within("dialog#gate-dialog[open]") do
      assert_selector "[data-gate-preview] li", count: 2
      fill_in "Motivo (obrigatório)", with: "o plano do ano"
      click_button "Aprovar e criar"
    end
    assert_selector "h1", text: onward
    assert Goal.exists?(title: "Encomendas para festas")

    visit "/configuracao/planejamento"
    assert_no_selector "#setup-tree"
    assert_equal [ "", "", "" ], typed
    click_button "Continuar"
    assert_selector "h1", text: onward
  end
end

class SetupPlanMobileTest < MobileSystemTestCase
  include PlanTreeSteps

  test "fits a phone with a long tree, a refusal and its gate" do
    fill_in "Título do objetivo", with: "Encomendas #{"muito " * 30}"
    fill_in "Título do projeto", with: "a" * 200
    fill_in "Prazo do entregável", with: "um dia"
    assert_fits
    click_button "Aprovar e criar"
    assert_selector "[data-field=due][aria-invalid=true]"
    assert_fits
    assert_operator find("[data-field=title][aria-label='Título do entregável']").native.size.width, :>=, 150

    fill_in "Título do entregável", with: "Tabela"
    fill_in "Prazo do entregável", with: "10/02/2027"
    click_button "Aprovar e criar"
    assert_selector "dialog#gate-dialog[open]"
    assert_fits
  end

  private
    def assert_fits
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth")
      assert_no_axe_violations
    end
end
