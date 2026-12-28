require "application_system_test_case"

# Revisão's writes in a real browser (P3-08; D-08, D-09, G-08; spec/04 §4–5), one test per kind of item: a question
# answered in one click and taken back with Desfazer, replied to and discarded; a proposal accepted and rejected; the
# batch accept through its one dialog; a duplicate pair merged and kept; and Início's inline answer, wired to the same
# writes. Axe in both themes with the decision on screen.
class ReviewWritesTest < ApplicationSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "answers a question in one click on its page, then takes the answer back with the toast's Desfazer" do
    visit question_path("ASK-0901")

    within("[data-question-card]") { click_button "outra pessoa" }

    assert_selector "#toasts", text: "ASK-0901 respondida."
    assert_selector "[data-message=answer]", text: "outra pessoa"
    assert_selector "[data-after] button", text: "Desfazer a resposta"
    assert_equal "respondida", questions(:empreiteiro).reload.status

    within("#toasts") { click_button "Desfazer" }

    assert_selector "[data-question-card] li[data-option='outra pessoa'] button"
    assert_equal [ "aberta", nil ], questions(:empreiteiro).reload.then { [ it.status, it.answer ] }
  end

  test "answers with its letter key, and takes the answer back with Desfazer a resposta and its reason" do
    visit question_path("ASK-0901")
    focus_page
    press "a"

    assert_selector "#toasts", text: "ASK-0901 respondida."
    assert_equal "caio-demo", questions(:empreiteiro).reload.answer

    focus_page
    press "u"
    within("dialog#gate-dialog[open][data-gate=reason]") do
      assert_selector "[data-gate-preview]", text: "Resposta: “caio-demo”"
      fill_in "Motivo (obrigatório)", with: "era o empreiteiro da obra vizinha"
      click_on "Desfazer a resposta"
    end

    assert_selector "#toasts", text: "Resposta de ASK-0901 desfeita"
    assert questions(:empreiteiro).reload.pending?
  end

  test "answers in the owner's own words through Outra coisa, confirmed in the dialog" do
    visit question_path("ASK-0901")

    find("[data-free-answer] summary").click
    fill_in "Sua resposta, com as suas palavras", with: "é o irmão do caio-demo"
    within("[data-free-answer]") { click_on "Responder" }
    within("dialog#gate-dialog[open][data-gate=confirm]") do
      assert_selector "[data-gate-preview]", text: "Resposta: “é o irmão do caio-demo”"
      click_on "Responder"
    end

    assert_selector "#toasts", text: "ASK-0901 respondida."
    assert_equal [ "é o irmão do caio-demo", true ], questions(:empreiteiro).reload.then { [ it.answer, it.free ] }
  end

  test "replies in the thread from the composer with Enter, and discards the question with its reason" do
    visit question_path("ASK-0901")

    find_field("Mensagem ao agente").send_keys "É o da reforma do salão?", :enter
    assert_selector "#toasts", text: "Mensagem enviada ao agente em ASK-0901."
    assert_selector "[data-message=owner]", text: "É o da reforma do salão?"
    assert questions(:empreiteiro).reload.pending?

    within("[data-question-card] footer") { click_on "Descartar" }
    within("dialog#gate-dialog[open][data-gate=reason]") do
      fill_in "Motivo (obrigatório)", with: "já resolvido na reunião de sexta"
      click_on "Descartar"
    end

    assert_selector "#toasts", text: "ASK-0901 descartada."
    assert_selector "[data-dropped]", text: "Descartada: “já resolvido na reunião de sexta”"
  end

  test "accepts the open proposal with a, and the queue goes on to the next" do
    visit reviews_path(item: "PROP-0902")
    focus_page
    press "a"

    assert_selector "#toasts", text: "Proposta PROP-0902 aceita."
    assert_no_selector "[data-review=PROP-0902]"
    assert proposals(:vitrine_no_plano).reload.accepted?
    assert_equal [ "owner", "ui", "proposals.accept" ], Approval.last.then { [ it.presence, it.via, it.command ] }
  end

  test "keeps the open item's keys to it: after j moves the selection away, a accepts nothing" do
    visit reviews_path(item: "PROP-0902")
    assert_selector "li[aria-current=true][data-review=PROP-0902][data-selected]"
    send_keys "j"
    assert_no_selector "li[data-review=PROP-0902][data-selected]"

    press "a"
    assert_no_selector "#toasts", text: "aceita"
    assert proposals(:vitrine_no_plano).reload.pending?
  end

  test "rejects a proposal with the reason its dialog asks, and Desfazer brings it back" do
    visit proposal_path("PROP-0902")
    focus_page
    press "x"

    within("dialog#gate-dialog[open][data-gate=reason]") do
      assert_selector "[data-gate-preview]", text: "PROP-0902 · “Incluir a vitrine nova no projeto da reforma”"
      fill_in "Motivo (obrigatório)", with: "a vitrine fica para 2027"
      click_on "Rejeitar"
    end

    assert_selector "#toasts", text: "Proposta PROP-0902 rejeitada."
    assert_selector "[data-settled]", text: "Motivo: a vitrine fica para 2027"

    within("#toasts") { click_button "Desfazer" }
    assert_selector "header p", text: "Proposta do agente · espera você"
    assert proposals(:vitrine_no_plano).reload.pending?
  end

  test "accepts the ticked proposals in one batch, one event and one approval each" do
    codes = Current.set(presence: "agent", actor_name: "claude-code") do
      Task.where(code: %w[ TASK-0904 TASK-0908 ]).map { Proposal.propose(kind: "fechar-acao", target: it, summary: "#{it.title}: feito", prov: "observado", source: "SRC-0001").code }
    end
    visit reviews_path

    codes.each { find("input[type=checkbox][value='#{it}']").click }
    assert_difference -> { Event.where(action: "proposal_accepted").count }, +2 do
      assert_difference -> { Approval.where(command: "review.accept_batch").count }, +2 do
        click_on "Aceitar selecionadas"
        within("dialog#gate-dialog[open][data-gate=confirm]") do
          codes.each { assert_selector "[data-gate-preview]", text: /#{it} · Fechar TASK-090/ }
          click_on "Aceitar as propostas"
        end
        assert_selector "#toasts", text: "2 propostas aceitas"
      end
    end

    codes.each { assert_no_selector "[data-review='#{it}']" }
    assert_equal 2, Approval.where(command: "review.accept_batch").distinct.count(:nonce)
    assert proposals(:vitrine_no_plano).reload.pending?, "an item not ticked is not accepted"
  end

  test "ticks the focused proposal with Space and leaves a door out of the batch" do
    visit reviews_path
    assert_selector "li[data-review=PROP-0901][data-selected]"
    send_keys "j"
    assert_selector "li[data-review=PROP-0902][data-selected]"
    send_keys :space
    assert find("input[type=checkbox][value=PROP-0902]").checked?

    send_keys "j"
    assert_selector "li[data-review=PROP-0904][data-selected]"
    send_keys :space
    assert_no_selector "input[type=checkbox][value=PROP-0904]"
  end

  test "merges a duplicate pair with Unir, and the toast's Desfazer brings the duplicate back" do
    keep = Current.set(presence: "owner") { Task.open(title: "Limpar o forno a lenha") }
    visit reviews_path(tipo: "duplicadas")

    within("li[aria-current=true]") do
      assert_text "Se unir: TASK-0901 entra em #{keep.code}"
      click_on "Unir"
    end

    assert_selector "#toasts", text: "TASK-0901 entrou em #{keep.code}, que fica."
    assert tasks(:forno).reload.merged?

    within("#toasts") { click_button "Desfazer" }
    assert_selector "[data-review='DUPE:#{keep.code}:TASK-0901']"
    assert tasks(:forno).reload.open?
  end

  test "keeps the two tasks of a pair at one press, and the pair leaves the queue" do
    keep = Current.set(presence: "owner") { Task.open(title: "Limpar o forno a lenha") }
    visit reviews_path(tipo: "duplicadas")

    within("li[aria-current=true]") { click_on "Manter as duas" }

    assert_selector "#toasts", text: "TASK-0901 × #{keep.code}: par julgado como tarefas diferentes"
    assert_selector "[data-reviews-none]"
    assert_no_selector "dialog[open]"
  end

  # A dialog used to stop a held key. Three pairs wait: the repeats judge none of the two nobody read (keyboard.md §1).
  test "judges one pair for a held x, and one for a held a, while a held j goes on moving" do
    Current.set(presence: "owner") { [ "Conferir o forno a lenha da esquina", "Conferir o forno a lenha da galeria" ].each { Task.open(title: it) } }
    visit reviews_path(tipo: "duplicadas")
    assert_selector "li[data-review^='DUPE:']", count: 3
    focus_page
    judged = DuplicatePair.count
    dropped = Task.where(status: "descartada").count

    hold "x"
    assert_selector "li[data-review^='DUPE:']", count: 2
    assert_equal judged + 1, DuplicatePair.count

    hold "a"
    assert_selector "#toasts", text: /entrou em TASK-\d+, que fica/
    assert_equal [ judged + 1, dropped + 1 ], [ DuplicatePair.count, Task.where(status: "descartada").count ]

    visit tasks_path(vista: "lista")
    assert_selector "tr[data-selected=true]"
    rows = all("tr[data-navigable-list-target~=item]").size
    hold "j"
    assert_operator rows, :>, 2
    assert_equal rows - 1, all("tr[data-navigable-list-target~=item]").find_index { it["data-selected"] == "true" }, "the repeats of j walk to the last row"
  end

  test "answers the first item inline on Início, confirmed in the dialog" do
    Proposal.where(status: "aberta").find_each { it.update_column(:status, "obsoleta") }
    visit root_path

    within("article[data-expanded][data-need=ASK-0901]") do
      choose "não sei"
      click_on "Responder"
    end
    within("dialog#gate-dialog[open][data-gate=confirm]") do
      assert_selector "[data-gate-preview]", text: "Resposta: “não sei”"
      click_on "Responder"
    end

    assert_current_path "/"
    assert_selector "#toasts", text: "ASK-0901 respondida."
    # The permission question ASK-0904 waits on, where the answered one stood.
    assert_selector "[data-need=ASK-0904]"
    assert_equal "não sei", questions(:empreiteiro).reload.answer
  end

  test "accepts a proposal from Início's one-line row through the gate's dialog" do
    visit root_path

    within("li[data-need=PROP-0902]") { click_on "Aceitar" }
    within("dialog#gate-dialog[open][data-gate=confirm]") do
      assert_selector "[data-gate-preview]",
        text: "Se aceitar: registra o seu sim e nada muda agora; com ele, um agente pode fazer o que a proposta diz: Mudar plano: “Incluir a vitrine nova no projeto da reforma”"
      click_on "Aceitar"
    end

    assert_selector "#toasts", text: "Proposta PROP-0902 aceita."
    assert_no_selector "li[data-need=PROP-0902]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA with each kind's decision on screen, and a batch's dialog open, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      Current.set(presence: "owner") { Task.open(title: "Limpar o forno a lenha") }

      [ reviews_path, reviews_path(item: "ASK-0901"), reviews_path(item: "PROP-0904"), reviews_path(tipo: "duplicadas"), question_path("ASK-0902"), root_path ].each do |path|
        visit path
        assert_selector "h1", count: 1
        assert_no_axe_violations
      end

      visit reviews_path
      click_on "Aceitar a proposta (1)"
      assert_selector "dialog#gate-dialog[open]"
      assert_no_axe_violations
    end
  end

  private
    # The key as a person holds it: down once, then the repeats the keyboard sends (event.repeat), for more than a second.
    def hold(key)
      stroke = { key:, code: "Key#{key.upcase}", text: key, windowsVirtualKeyCode: key.upcase.ord }
      page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyDown", **stroke)
      20.times do
        sleep 0.06
        page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyDown", autoRepeat: true, **stroke)
      end
      page.driver.browser.execute_cdp("Input.dispatchKeyEvent", type: "keyUp", **stroke.except(:text))
    end

    def focus_page
      find("main h1").click
    end

    def press(*keys)
      page.driver.browser.action.send_keys(*keys).perform
    end
end
