require "application_system_test_case"

# The setup wizard in a real browser (spec/08 §4, P8-04a): a first run by the keyboard, from the launcher's link to
# Início, with what he typed kept while he adds a shift; and the same page on a phone.
module SetupSteps
  extend ActiveSupport::Concern

  included do
    setup do
      reduce_motion
      Person.where(owner: true).update_all(owner: false)
      Shift.delete_all
      visit dev_session_path
      assert_selector "h1", text: "Início"
      visit "/configuracao/inicio"
      assert_selector "h1", text: "Bem-vindo ao Brain"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    # A toast stays until he dismisses it, so at the end of the page Continuar must be above it, never under it.
    def assert_onward_clear_of_the_toast
      assert_selector "#toasts .alert"
      bottom, top = page.evaluate_script(<<~JS)
        (() => {
          window.scrollTo(0, document.documentElement.scrollHeight)
          return [ document.querySelector("main footer .btn-primary").getBoundingClientRect().bottom, document.querySelector("#toasts .alert").getBoundingClientRect().top ]
        })()
      JS
      assert_operator bottom, :<=, top, "the toast covers Continuar"
    end
end

class SetupSystemTest < ApplicationSystemTestCase
  include SetupSteps

  test "goes through the first run by the keyboard, and leaves and comes back to the same step" do
    find("main h1").click
    press :control, :enter
    assert_selector "h1", text: "Você e sua rotina"
    find("main h1").click
    press "v"
    assert_selector "h1", text: "Bem-vindo ao Brain"
    assert_page_settled
    visit "/configuracao/voce"
    find("main h1").click
    press "q"
    assert_selector "h1", text: "Início"
    find("main h1").click
    press "q"
    assert_selector "h1", text: "Você e sua rotina"

    fill_in "Nome", with: "Você da Silva-demo"
    until_answered { press :control, :enter }
    assert_selector "[data-missing-shifts]", text: "Cadastre pelo menos um turno de trabalho"
    assert_nil Person.find_by(owner: true)

    until_answered { click_button "Acrescentar turno" }
    assert_selector "[data-stretch='08:00–12:00']", count: 5
    assert_no_selector "[data-missing-shifts]"
    assert_field "Nome", with: "Você da Silva-demo"
    assert_selector "#introduction_called_error", text: "Diga como você quer ser chamado"
    assert_onward_clear_of_the_toast

    fill_in "Como chamar", with: "Mestre-demo"
    until_answered { press :control, :enter }
    assert_selector "h1", text: Setup.new.then { it.after(it.find("voce")).title }
    assert_equal "Mestre-demo", Person.owner.name
    find("main h1").click
    press "q"
    assert_selector "h1", text: "Início"

    visit Setup.new.steps.last.path
    assert_selector "h1", text: Setup.new.steps.last.title
    find("main h1").click
    press :control, :enter
    assert_selector "h1", text: "Início"
    assert_no_selector "[data-setup]"
  end

  test "keeps what he typed through another's write, and shows the keys of the page" do
    visit "/configuracao/voce"
    fill_in "Nome", with: "Você da Silva-demo"
    until_refreshed { acting_as(:owner) { Shift.add(days: "7", start_time: "08:00", end_time: "12:00") } }
    assert_selector "[data-stretch]", count: 1
    assert_field "Nome", with: "Você da Silva-demo"

    find("main h1").click
    press "?"
    within("dialog#cheatsheet") { %w[ Continuar Voltar Sair ].each { assert_selector "li[data-keyshortcuts]", text: it } }
    assert_no_axe_violations
  end
end

class SetupMobileTest < MobileSystemTestCase
  include SetupSteps

  test "fits a phone, with the step on one line" do
    Setup.new.steps.map(&:path).each do |path|
      visit path
      assert_text(/Passo \d+ de #{Setup.new.steps.size}/)
      assert_no_selector "nav[aria-label='Passos da configuração']", visible: true
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
      # The same with wider letters, as other systems' fonts have: this Mac's let a row pass that CI's Linux does not.
      wide, window = page.evaluate_script(<<~JS)
        (() => {
          const letters = new CSSStyleSheet(), page = document.documentElement
          letters.replaceSync("* { letter-spacing: 0.12em !important; transition: none !important }")
          document.adoptedStyleSheets.push(letters)
          const widths = [ page.scrollWidth, page.clientWidth ]
          document.adoptedStyleSheets.pop()
          return widths
        })()
      JS
      assert_operator wide, :<=, window, "#{path}, with wide letters"
      assert_no_axe_violations
    end
  end

  test "keeps Continuar clear of the toast of a shift he added" do
    visit "/configuracao/voce"
    until_answered { click_button "Acrescentar turno" }
    assert_selector "[data-stretch='08:00–12:00']", count: 5
    assert_onward_clear_of_the_toast
  end

  test "comes back to the setup from the drawer" do
    visit root_path
    click_button "Abrir o menu"
    assert_no_axe_violations
    click_link "Continuar a configuração"
    assert_selector "h1", text: "Bem-vindo ao Brain"
  end
end
