require "application_system_test_case"

# Objetivos e projetos drafted by his agent, in a real browser (spec/08 §4, P8-04i): described, read, accepted beside what he typed by
# hand, and approved; and each state on a phone. The agent is the fake home's (FakeHarnessMachine), its run executed here.
module PlanDraftSteps
  extend ActiveSupport::Concern

  PATH = "/configuracao/planejamento"
  GOALS = [ { title: "Abrir o segundo ponto", horizon: "2027-06-30", projects: [ { title: "Reformar a galeria", deliverables: [ { title: "Licença de funcionamento" } ] } ] } ].freeze

  included do
    include ConnectedAgent, DiskFixtures

    setup do
      reduce_motion
      @harness_machine.install_program("claude-code")
      connect_agent
      visit dev_session_path
      assert_selector "h1", text: "Início"
      page.execute_script("sessionStorage.clear()")
      visit PATH
      assert_selector "h1", text: "Objetivos e projetos"
    end
  end

  private
    def press(*keys)
      action = page.driver.browser.action
      keys.size > 1 ? action.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform : action.send_keys(*keys).perform
    end

    def typed = page.evaluate_script("[...document.querySelectorAll('#tree [data-line=goals]')].map((line) => line.querySelector('[data-field=title]').value).filter(Boolean)")

    # Of the ways' keys, the page has these, each on a control in sight (keyboard.md §1).
    def assert_way_keys(*keys)
      assert_selector "#setup-plan [data-row-key][aria-keyshortcuts]", count: keys.size
      assert_equal keys, all("#setup-plan [data-row-key][aria-keyshortcuts]").map { it["aria-keyshortcuts"] }.sort
      assert_selector "#setup-plan [data-row-key]:not([aria-keyshortcuts])", visible: :hidden, count: 3 - keys.size
    end

    def finish(goals: GOALS)
      out = JSON.generate(type: "result", is_error: false, result: JSON.generate(goals:), permission_denials: [])
      @harness_machine.answer = ->(_call) { FakeHarnessMachine::Result.new(ok: true, out:, code: 0, timed_out: false) }
      Run.where(kind: "setup_draft").last.execute_now
    end

    # Nothing goes past the window's edge, with wider letters too, as other systems' fonts have.
    def assert_fits
      page.evaluate_script(<<~JS).then { |wide, window| assert_operator wide, :<=, window }
        (() => {
          const letters = new CSSStyleSheet(), page = document.documentElement
          letters.replaceSync("* { letter-spacing: 0.12em !important; transition: none !important }")
          document.adoptedStyleSheets.push(letters)
          const widths = [ page.scrollWidth, page.clientWidth ]
          document.adoptedStyleSheets.pop()
          return widths
        })()
      JS
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth")
      assert_no_axe_violations
    end
end

class SetupPlanDraftTest < ApplicationSystemTestCase
  include PlanDraftSteps

  test "describes, reads the draft, joins it to what he typed by hand meanwhile, and approves it, by the keyboard" do
    assert_text "Escolha um jeito de começar"
    press "n"
    press "c"
    assert_no_selector "#setup-tree"
    assert_no_selector "[role=alert]"

    press "d"
    fill_in "Explique com as suas palavras", with: "Abrir o segundo ponto até 30/06/2027: reformar a galeria"
    find("main h1").click
    press "s"
    assert_selector "input[type=file]"
    until_refreshed { acting_as(:owner) { Goal.add(title: "Domingos") } }
    assert_checked_field "way-arquivo"
    assert_way_keys "p"
    press "d"
    assert_field "Explique com as suas palavras", with: "Abrir o segundo ponto até 30/06/2027: reformar a galeria"
    find("main h1").click
    until_answered { press "p" }
    assert_selector "h2", text: "Leitura do que você deu à configuração"
    assert_field "Explique com as suas palavras", with: ""

    find("main h1").click
    press "f"
    fill_in "Título do objetivo", with: "Encomendas para festas"
    until_refreshed { finish }
    assert_selector "[data-plan-draft=waiting]", text: /Licença de funcionamento\s+palavras do agente/
    assert_equal [ "Encomendas para festas" ], typed
    assert_fits

    find("main h1").click
    press "a"
    assert_selector "[data-draft-joined]:focus"
    assert_equal [ "Encomendas para festas", "Abrir o segundo ponto" ], typed
    assert_way_keys "c", "n"
    assert_selector "[data-plan-draft=taken]"
    assert_fits
    visit PATH
    assert_checked_field "way-mao"
    assert_way_keys "c", "n"
    assert_equal [ "Encomendas para festas", "Abrir o segundo ponto" ], typed

    find("main h1").click
    press "c"
    within("dialog#gate-dialog[open]") do
      assert_selector "[data-gate-preview]", text: "2 objetivos, 1 projeto, 1 entregável"
      fill_in "Motivo (obrigatório)", with: "o plano do ano"
      until_read
      press :control, :enter
    end
    assert_selector "[data-standing-plan]", text: "Abrir o segundo ponto"
    assert_no_selector "[data-plan-draft]"
  end

  test "keeps what he typed by hand when the draft he accepts is gone, and says where the draft before is meanwhile" do
    acting_as(:owner) { Setup::PlanRequest.new(way: "descrever", description: "Abrir o segundo ponto").tap(&:save) }.original.code.then { |code| acting_as(:owner) { Setup::PlanDraft.start_now(code) } }
    finish
    visit PATH
    choose "Fazer à mão"
    fill_in "Título do objetivo", with: "Encomendas para festas"
    until_answered { click_button "Pedir de novo" }
    assert_text "O rascunho anterior continua guardado"
    acting_as(:owner) { Run.where(kind: "setup_draft").last.cancel }
    visit PATH
    assert_selector "[data-plan-draft=waiting]"
    Setup::PlanDraft.current.run.record_draft(nil)
    until_answered { click_button "Aceitar e ajustar à mão" }
    assert_text "Este rascunho não está mais aqui"
    assert_equal [ "Encomendas para festas" ], typed
  end

  test "keeps what he has not sent through every way out of the step, and Continuar says so once" do
    words = "Abrir o segundo ponto, porque a fila não cabe mais"
    ways = [ -> { visit PATH }, -> { click_link "Voltar" }, -> { click_link "Sair e continuar depois" }, -> { find("[data-command=setup-skip]").click }, -> { click_link "Boas-vindas" },
      -> { visit(PATH) && click_link("Voltar") && page.go_back } ]
    choose "Descrever"
    fill_in "Explique com as suas palavras", with: words
    ways.each do |leave|
      instance_exec(&leave)
      sleep 0.2 # the page he left for, whichever it is
      visit PATH
      assert_field "Explique com as suas palavras", with: words
      assert_checked_field "way-descrever"
      assert_way_keys "p"
    end

    choose "Fazer à mão"
    find("main h1").click
    press :control, :enter
    assert_selector "[data-plan-request-target=unsent]:focus", text: "Você deu isto e ainda não enviou"
    assert_checked_field "way-descrever"
    assert_selector "h1", text: "Objetivos e projetos"
    assert_fits
    click_button "Continuar"
    assert_no_selector "h1", text: "Objetivos e projetos"
    visit PATH
    assert_selector "h1", text: "Objetivos e projetos"
    assert_no_checked_field "way-descrever"
    assert_nil page.evaluate_script("sessionStorage.getItem('brain-setup-plan-request')")
  end

  test "gives back the box he did not send, forgets what was sent from elsewhere, and names a file it could not keep" do
    choose "Descrever"
    fill_in "Explique com as suas palavras", with: "Reformar a galeria"
    choose "Subir um arquivo"
    attach_file "plan_request[file]", file_fixture("manual-do-forno.md")
    until_answered { click_button "Pedir o rascunho" }
    assert_selector "[data-kept]", text: "manual-do-forno.md"
    assert_field "Explique com as suas palavras", with: "Reformar a galeria"

    acting_as(:owner) { Setup::PlanRequest.new(way: "descrever", description: "Reformar a galeria").save }
    visit PATH
    assert_selector "[data-kept]", count: 2
    assert_no_checked_field "way-descrever"
    choose "Descrever"
    assert_field "Explique com as suas palavras", with: ""

    choose "Subir um arquivo"
    attach_file "plan_request[file]", file_fixture("manual-do-forno.md")
    choose "Fazer à mão"
    click_button "Continuar"
    assert_checked_field "way-arquivo"
    assert_selector "[data-plan-request-target=unsent]"
    visit PATH
    assert_selector "[data-plan-request-target=lost]", text: "Você tinha escolhido o arquivo “manual-do-forno.md” e não enviou"

    here = current_window
    fill = "Outro texto"
    choose "Descrever"
    fill_in "Explique com as suas palavras", with: fill
    other = open_new_window
    within_window(other) do
      visit PATH
      choose "Descrever"
      assert_field "Explique com as suas palavras", with: ""
      fill_in "Explique com as suas palavras", with: "Da outra aba"
    end
    other.close
    switch_to_window here
    assert_field "Explique com as suas palavras", with: fill
  end

  test "takes nothing he types in the editor while the draft he accepted is on its way" do
    acting_as(:owner) { Setup::PlanRequest.new(way: "descrever", description: "Abrir o segundo ponto").tap(&:save) }.original.code.then { |code| acting_as(:owner) { Setup::PlanDraft.start_now(code) } }
    finish
    visit PATH
    choose "Fazer à mão"
    just_before(Setup::PlanDraft, :find) { sleep 1.5 }
    click_button "Aceitar e ajustar à mão"
    assert_selector "#setup-tree[inert]"
    assert_selector "[data-draft-joined]", text: "Licença de funcionamento"
    assert_no_selector "#setup-tree[inert]"
  end

  test "asks from a file, cancels, and brings the editor in sight when Continuar is refused" do
    choose "Subir um arquivo"
    attach_file "plan_request[file]", file_fixture("manual-do-forno.md")
    until_answered { click_button "Pedir o rascunho" }
    assert_selector "[data-kept]", text: "manual-do-forno.md"
    assert_equal "", find("#plan_request input[type=file]").value

    find("main h1").click
    press "x"
    within("dialog#gate-dialog[open]") { assert_selector "[data-gate-act]", text: "Cancelar o trabalho" }
    until_read
    until_answered { press "a" }
    assert_selector "[data-draft-ended]", text: "Você cancelou o último pedido"
    choose "Descrever"
    until_answered { click_button "Pedir o rascunho" }
    assert_selector "[role=alert]", text: "Escreva o que você quer alcançar primeiro"
    assert_way_keys "p"
    refused = page.evaluate_script("getComputedStyle(document.querySelector('#plan_request_description')).borderColor")
    choose "Subir um arquivo"
    assert_no_text "Escreva o que você quer alcançar primeiro"
    choose "Descrever"
    assert_selector "#way-descrever-text"
    assert_selector "#way-arquivo-text"
    assert_selector "#plan_request_description[aria-invalid][aria-describedby]"
    fill_in "Explique com as suas palavras", with: "Ainda escrevendo"
    assert_no_text "Escreva o que você quer alcançar primeiro"
    assert_no_selector "#plan_request_description[aria-invalid], #plan_request_description[aria-describedby]"
    find("main h1").click
    assert_not_equal refused, page.evaluate_script("getComputedStyle(document.querySelector('#plan_request_description')).borderColor")
    page.execute_script("document.querySelector('#tree').requestSubmit()")
    assert_selector "#setup-tree [role=alert]", text: "Adicione pelo menos um objetivo com título, ou pule este passo"
    assert_way_keys "c", "n"
    # Refused again, the editor comes back the same size.
    page.execute_script("document.querySelector('#setup-tree').dataset.before = true; document.querySelector('#tree').requestSubmit()")
    assert_no_selector "#setup-tree[data-before]"
    assert_way_keys "c", "n"
    choose "Descrever"
    assert_field "Explique com as suas palavras", with: "Ainda escrevendo"
    choose "Subir um arquivo"
    until_answered { click_button "Pedir o rascunho" }
    assert_selector "#plan_request_arquivo_error"
    attach_file "plan_request[file]", file_fixture("manual-do-forno.md")
    assert_no_selector "#plan_request_arquivo_error"
    assert_no_selector "#plan_request input[type=file][aria-invalid]"
  end
end

class SetupPlanDraftMobileTest < MobileSystemTestCase
  include PlanDraftSteps

  test "fits a phone in every state, with wide letters too" do
    assert_fits
    choose "Subir um arquivo"
    assert_fits
    choose "Descrever"
    fill_in "Explique com as suas palavras", with: "a" * 200
    until_answered { click_button "Pedir o rascunho" }
    assert_selector "h2", text: "Leitura do que você deu à configuração"
    assert_fits
    until_refreshed { finish goals: [ { title: "a" * 200, projects: [ { title: "Reforma #{"muito " * 20}", deliverables: [ { title: "b" * 90 } ] } ] } ] }
    assert_selector "[data-plan-draft=waiting]"
    assert_fits
    until_answered { click_button "Descartar" }
    assert_selector "[data-plan-draft=discarded]"
    assert_fits
    until_answered { click_button "Ver o rascunho de novo" }
    click_button "Aceitar e ajustar à mão"
    assert_selector "[data-draft-joined] li", minimum: 2
    assert page.evaluate_script("(([ words, titles ]) => words.bottom <= titles.top && titles.width > words.width * 0.8)([ 'p', 'ul' ].map((part) => document.querySelector(`[data-draft-joined] ${part}`).getBoundingClientRect()))"), "the titles stand beside the words, not under them"
    assert_fits
    choose "Subir um arquivo"
    attach_file "plan_request[file]", file_fixture("manual-do-forno.md")
    click_button "Continuar"
    assert_selector "[data-plan-request-target=unsent]"
    assert_fits
  end
end
