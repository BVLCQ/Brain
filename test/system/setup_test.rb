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

    # A toast stays until he dismisses it, so at the end of the page Continuar must stand clear of it: beside it, or above.
    def assert_onward_clear_of_the_toast
      assert_selector "#toasts .alert"
      covered = page.evaluate_script(<<~JS)
        (() => {
          window.scrollTo(0, document.documentElement.scrollHeight)
          const [ onward, toasts ] = [ "main footer .btn-primary", "#toasts" ].map((part) => document.querySelector(part).getBoundingClientRect())
          return onward.bottom > toasts.top && toasts.right > onward.left
        })()
      JS
      assert_not covered, "the toast covers Continuar"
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

  test "stands a toast beside the step, never over it" do
    page.driver.browser.manage.window.resize_to(1440, 700)
    visit "/configuracao/voce"
    until_answered { click_button "Acrescentar turno" }
    assert_selector "#toasts .alert"
    toast, step = page.evaluate_script(%([ document.querySelector("#toasts").getBoundingClientRect().right, document.querySelector("main").getBoundingClientRect().left ]))
    assert_operator toast, :<=, step
    assert_operator page.evaluate_script(%(document.querySelector("#toasts .alert span").getBoundingClientRect().width)), :>, 120, "its words have the column's width"
  ensure
    # The window is the next test's too.
    page.driver.browser.manage.window.resize_to(*self.class::DESKTOP)
  end

  test "keeps the cards beside the questions together" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit "/configuracao/sobre"
    above, below = page.evaluate_script(%([ document.querySelector("[aria-labelledby=setup-documents]").getBoundingClientRect().bottom, document.querySelector("[data-setup-draft]").getBoundingClientRect().top ]))
    assert_operator below - above, :<=, 24
  end

  test "gives Fechar the red toast's own colour, in both themes" do
    %w[ light dark ].each do |theme|
      page.execute_script(<<~JS, theme)
        document.documentElement.dataset.theme = arguments[0]
        document.getElementById("toasts").innerHTML = `<div class="alert alert-error"><span>Algo falhou</span><button type="button" class="btn btn-ghost btn-xs">Fechar</button></div>`
      JS
      text, control = page.evaluate_script(%([ ...document.querySelectorAll("#toasts span, #toasts button") ].map((part) => getComputedStyle(part).color)))
      assert_equal text, control, theme
      assert_no_axe_violations
    end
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

  test "has Voltar and Continuar in one place on every step, whatever else its foot has" do
    places = Setup.new.steps.drop(1).to_h do |step|
      visit step.path
      assert_text(/Passo \d+ de \d+/)
      [ step.key, page.evaluate_script(<<~JS) ]
        (() => {
          const foot = document.querySelector("main footer"), top = foot.getBoundingClientRect().top
          const [ back, onward ] = [ foot.querySelector("a"), foot.querySelector("[data-onward] .btn-primary, [data-onward] .btn") ].map((part) => part.getBoundingClientRect())
          return [ Math.round(back.top - top), Math.round(back.left), Math.round(onward.top - top), Math.round(onward.right) ]
        })()
      JS
    end
    assert_equal 1, places.values.uniq.size, places
  end

  test "gives each field its room, and hides none of the three systems" do
    width = ->(part) { page.evaluate_script("document.querySelector(#{part.to_json}).getBoundingClientRect().width") }
    visit "/configuracao/agente?agente=outro"
    assert_selector "[data-mcp-address]"
    assert_operator width.("[data-mcp-address]"), :>, 180
    visit "/configuracao/planejamento"
    choose "Fazer à mão"
    assert_selector "#tree"
    %w[ goals projects deliverables ].each { assert_operator width.("#tree [data-line=#{it}] [data-field=title]"), :>, 220 }

    visit "/configuracao/maquina"
    find("#setup-systems summary").click
    region = find("#setup-systems [role=region]")
    assert_equal region.evaluate_script("this.clientWidth"), region.evaluate_script("this.scrollWidth")
    I18n.t("setup.machine.systems.names").each_value { assert_selector "#setup-systems td", text: it, minimum: 1 }
  end

  test "keeps Continuar clear of several toasts at once" do
    visit "/configuracao/sobre"
    page.execute_script(<<~JS)
      document.getElementById("toasts").innerHTML = `<div class="alert"><span>${"O passo ficou para depois. ".repeat(6)}</span><button class="btn btn-xs">Fechar</button></div>`.repeat(3)
    JS
    assert_onward_clear_of_the_toast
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
