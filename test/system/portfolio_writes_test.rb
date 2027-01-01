require "application_system_test_case"

# The opportunities' writes in a real browser (P3-11b, K-02; the owner's picks A of `oportunidades` and `oportunidade`):
# Nova oportunidade with n over the board, a refused save with what was typed, the card's Mover (no em-andamento while
# unpromoted, the laterals' reason asked), the page's Editar (e), Renomear (r), Promover (p) through the structural
# gate's dialog, Confirmar (c) and Dar notas (i) in the ICE block and Reforçar com fonte (f) on the sheet. Every key
# presses a visible control; axe in both themes.
class PortfolioWritesTest < ApplicationSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "creates an opportunity with n over the board, lands on its page with a toast, and takes it out of the flow with Desfazer" do
    visit "/portfolio?aba=oportunidades"
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Nova oportunidade"
    fill_in "Título", with: "Fila do balcão no app"
    pick "Área", "ate", "Atendimento"
    fill_in "Problema", with: "os pedidos do balcão ficam no caderno"
    click_button "Registrar oportunidade"

    assert_selector "h2", text: /OPP-\d+ · Fila do balcão no app/
    opportunity = Opportunities::Opportunity.find_by!(title: "Fila do balcão no app")
    assert_current_path "/portfolio/#{opportunity.code}"
    assert_equal [ "ideia", "atendimento" ], [ opportunity.reload.status, opportunity.area_slug ]
    within("#toasts") { assert_text "#{opportunity.code} registrada." }

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_equal "descartada", opportunity.reload.status
  end

  test "puts Nova oportunidade back with what was typed when the server refuses the save, the refusal beside the field" do
    visit "/portfolio?aba=oportunidades"
    focus_page
    press "n"
    assert_selector "dialog[open] h2", text: "Nova oportunidade"

    fill_in "Título", with: "Primeira\u2028segunda"
    pick "Área", "ate", "Atendimento"
    click_button "Registrar oportunidade"

    assert_selector "dialog[open] h2", text: "Nova oportunidade" # the form comes back over the page
    assert_selector "dialog[open] [data-field=title] [data-field-error]", text: "título: use uma linha só, não vazia"
    assert_no_text "opportunity_added" # never the event's name
    assert_field "Título", with: "Primeira\u2028segunda"
    assert_no_text "translation missing"
    assert_equal 2, Opportunities::Opportunity.count, "a refused save records nothing"
  end

  test "moves a card with Mover, whose select offers no Em andamento while the record was not promoted, and asks the lateral's reason" do
    visit "/portfolio?aba=oportunidades"
    within("[data-opportunity=OPP-0091]") { click_link "Mover" }

    assert_selector "dialog[open] h2", text: "Mover OPP-0091"
    assert_selector "dialog[open] [data-field=status] select option", count: 8
    assert_no_selector "dialog[open] [data-field=status] select option[value='em-andamento']"
    assert_text "Em andamento só pela promoção ao plano."

    select "Em espera", from: "Estágio"
    click_button "Mover"
    assert_selector "dialog[open] [data-field=reason] [data-field-error], dialog[open] [data-form-error]", text: /pede o motivo/
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status

    fill_in "Motivo", with: "depois do Natal"
    click_button "Mover"
    assert_selector "#toasts", text: "OPP-0091 movida de estágio."
    assert_equal "em-espera", opportunities_opportunities(:encomendas).reload.status
    # the page shows why it was set aside
    assert_selector "[data-reason]", text: /motivo: depois do Natal/

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status
  end

  test "edits with e sending only what changed and renames with r" do
    opportunity = opportunities_opportunities(:encomendas)
    visit "/portfolio/OPP-0091"
    focus_page
    press "e"

    assert_selector "dialog[open] h2", text: "Editar OPP-0091"
    assert_no_selector "dialog[open] [data-field=title]" # the title is rename's, never a field of the edit
    fill_in "Horas por mês a ganhar", with: "12.5" # a number field: the browser takes the dot, never the comma
    until_answered { press [ :control, :enter ] }

    assert_selector "#toasts", text: "OPP-0091 atualizada."
    assert_equal 12.5, opportunity.reload.hours_saved
    assert_equal %w[ hours_saved ], opportunity.events.order(:id).last.particulars["after"].keys

    focus_page
    press "r"
    assert_selector "dialog[open] h2", text: "Renomear OPP-0091"
    fill_in "Título", with: "Encomendas de Natal pelo site"
    until_answered { press [ :control, :enter ] }

    assert_selector "#toasts", text: "OPP-0091 renomeada."
    assert_selector "h2", text: "OPP-0091 · Encomendas de Natal pelo site"
    assert_equal "Encomendas de Natal pelo site", opportunity.reload.title
  end

  test "confirms a suggested ICE with c, gives the axes with i against the rubric, and reinforces with f" do
    visit "/portfolio/OPP-0092"
    assert_selector "[data-ice-block=suggested]"
    assert_selector "[data-ice-suggested] [data-command='opportunity-ice-confirm'][aria-keyshortcuts='c']", text: "Confirmar"

    focus_page
    press "c"
    assert_selector "#toasts", text: "OPP-0092: ICE anotado."
    assert_not opportunities_opportunities(:levain_automatico).reload.ice_suggested

    focus_page
    press "i"
    assert_selector "dialog[open] h2", text: "Notas do ICE de OPP-0092"
    assert_selector "dialog[open] [data-field=impact] select option[value='4']", text: /4 · ganho claro/
    select "3", from: "Impacto"
    select "3", from: "Confiança"
    select "3", from: "Facilidade"
    press [ :control, :enter ]

    assert_selector "#toasts", text: "OPP-0092: ICE anotado."
    assert_equal 27, opportunities_opportunities(:levain_automatico).reload.score
    assert_selector "[data-ice-block=confirmed]"

    focus_page
    press "f"
    assert_selector "dialog[open] h2", text: "Reforçar OPP-0092 com uma fonte"
    fill_in "Fonte", with: "SRC-0002"
    press [ :control, :enter ]

    assert_selector "#toasts", text: "OPP-0092 reforçada com uma fonte."
    assert_equal 2, opportunities_opportunities(:levain_automatico).reload.evidence_count
    # evidence only accumulates: the toast takes no Desfazer
    within("#toasts") { assert_no_selector "form[action*='/desfazer']" }
  end

  test "promotes with p through the structural gate's dialog, which shows what it creates and asks the reason" do
    visit "/portfolio/OPP-0091"
    focus_page
    press "p"

    assert_selector "dialog[open] h2", text: "Promover OPP-0091 ao plano"
    select "Projeto sob um objetivo", from: "Nível"
    pick "Objetivo", "sustos", "Primeiro ponto sem sustos"
    click_button "Promover"

    assert_selector "dialog#gate-dialog[open] h2", text: "Mudança estrutural"
    assert_selector "dialog#gate-dialog[open] [data-gate-act]", text: /Promover esta oportunidade ao plano/
    within("dialog#gate-dialog[open]") do
      assert_text "novo projeto sob GOAL-91: “Encomendas de Natal por mensagem”"
      assert_text "objetivo de destino: GOAL-91 “Primeiro ponto sem sustos”, ativo"
      assert_text "estágio de OPP-0091: Triagem → Em andamento"
    end

    fill_in "Motivo (obrigatório)", with: "vale um projeto"
    until_read
    press [ :control, :enter ]

    assert_selector "#toasts", text: "OPP-0091 promovida ao plano."
    opportunity = opportunities_opportunities(:encomendas)
    assert_equal [ "em-andamento", "project" ], [ opportunity.reload.status, opportunity.promoted_level ]
    assert_selector "[data-promotion]", text: /Promovida ao plano/
    # a promotion is irreversible: the toast takes no Desfazer
    within("#toasts") { assert_no_selector "form[action*='/desfazer']" }
    assert_equal 1, Approval.where(command: "opportunities.promote").count
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the forms, the gate and the pages in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit "/portfolio?aba=oportunidades"
      assert_selector "a[href='/opportunities/add']", text: "Nova oportunidade"
      assert_no_axe_violations

      visit "/opportunities/add"
      assert_selector "dialog[open] h2", text: "Nova oportunidade"
      assert_no_axe_violations

      # The refusal of one alike, with its box (P4-19).
      acting_as(:owner) { Opportunities::Opportunity.add(title: "Encomendas pelo site", area: "atendimento") }
      fill_in "Título", with: "Encomendas pelo site"
      pick "Área", "ate", "Atendimento"
      click_button "Registrar oportunidade"
      assert_selector "dialog[open] [data-form-judgement]"
      assert_no_axe_violations

      visit "/portfolio/OPP-0091"
      focus_page
      press "p"
      assert_selector "dialog[open] h2", text: "Promover OPP-0091 ao plano"
      assert_no_axe_violations
      # Straight from the form to its gate: an Esc visit between the two leaves a morph that the audit can catch
      # mid-flight under load (pitfall 40); the Esc behaviour itself is the promote flow's ground above.
      click_button "Promover"
      assert_selector "dialog#gate-dialog[open] textarea[name=reason]" # the stream applied before the audit
      assert_no_axe_violations
    end
  end

  # P4-19: the refusal says which one is alike, and the box under it is the way to go on, by the keyboard here.
  test "shows the idea too like the one he writes, and records it once he ticks that it is another" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(title: "Encomendas pelo site", area: "atendimento") }

    visit "/opportunities/add"
    fill_in "Título", with: "Encomenda pelo site"
    pick "Área", "ate", "Atendimento"
    find_field("Problema").click
    press [ :control, :enter ]

    assert_selector "dialog[open] [data-form-error]", text: "#{twin.code} · Encomendas pelo site"
    assert_no_text "not_duplicate_of"
    box = find("dialog[open] [data-form-judgement] input[type=checkbox]")
    assert_not box.checked?
    assert_equal "Encomenda pelo site", find_field("Título").value

    box.send_keys :space
    assert box.checked?
    click_button "Registrar oportunidade"
    assert_selector "h2", text: "· Encomenda pelo site"
    assert_equal [ twin.code ], Opportunities::Opportunity.order(:id).last.events.sole.particulars["not_duplicate_of"]
  end

  private
    def focus_page
      find("main h1").click
    end

    # A key, or a chord given as an array (the control key held down while the other goes).
    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end

    # Types in a combobox and picks the option the server lists, with the keyboard.
    def pick(label, text, option)
      box = find_field(label, match: :first)
      box.fill_in with: text
      assert_selector "[role=listbox]:not([hidden]) [role=option]", text: option
      find("[role=listbox]:not([hidden]) [role=option]", text: option).click
    end
end

# The opportunities' dialogs at a phone's width (E-21): a sheet inside the screen with its submit reachable, no keys,
# and the page under it on the screen.
class PortfolioWritesMobileTest < MobileSystemTestCase
  include TaskTestHelper

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps the pages and the dialogs inside the screen at a phone's width" do
    [ "/portfolio?aba=oportunidades", "/portfolio/OPP-0091" ].each do |path|
      visit path
      assert_selector "h1", text: "Portfólio"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "#{path}: nothing runs off the side"
    end

    visit "/portfolio?aba=oportunidades"
    assert_selector "[data-command='opportunity-card-move']", visible: :all, minimum: 1 # the board scrolls sideways
    assert_no_axe_violations

    visit "/opportunities/add"
    assert_selector "dialog[open] h2", text: "Nova oportunidade"
    box = find("dialog#form-dialog[open] .modal-box").rect
    assert_operator box.x + box.width, :<=, 390, "the dialog stays inside the screen"
    assert_selector "button[type=submit]", text: "Registrar oportunidade"
    assert_no_axe_violations
  end

  test "asks about the idea alike inside the screen, with the whole line of the box to touch" do
    acting_as(:owner) { Opportunities::Opportunity.add(title: "Encomendas pelo site", area: "atendimento") }

    visit "/opportunities/add"
    fill_in "Título", with: "Encomendas pelo site"
    box = find_field("Área", match: :first)
    box.fill_in with: "ate"
    find("[role=listbox]:not([hidden]) [role=option]", text: "Atendimento").click
    execute_script "const box = document.querySelector('dialog[open] .modal-box'); box.scrollTop = box.scrollHeight"
    assert_no_selector "dialog[open] h2", text: "Nova oportunidade", obscured: false, wait: 0
    click_button "Registrar oportunidade"

    # He had read down to the foot of the sheet: what was refused, at its top, is in view again.
    assert_selector "dialog[open] [data-form-error]", obscured: false
    line = find("dialog[open] [data-form-judgement]")
    assert_operator line.rect.x + line.rect.width, :<=, 390
    line.click
    assert line.find("input").checked?
    assert_no_axe_violations
  end
end
