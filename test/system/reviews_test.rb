require "application_system_test_case"

# Revisão in a real browser on the bakery (spec/04 §4–5, E-09, D-09): the queue in the owner's pick A of `revisao`, one
# item open with its gate read-only, filtered by kind; a proposal's page; a duplicate pair open in place; and a
# question's page in his pick L of `pergunta`, the question pinned under the conversation. Axe in both themes.
class ReviewsTest < ApplicationSystemTestCase
  PAGES = %w[ /revisao /revisao/PROP-0904 /revisao/ASK-0901 ].freeze

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens a proposal from the queue, the first item open in full and the others one line each" do
    within("aside") { click_link "Revisão" }

    assert_current_path "/revisao"
    assert_selector "article[data-review-item]", count: 1
    within("li[aria-current=true][data-review=PROP-0901]") do
      assert_selector "[data-why] p", text: /por que está aqui/i
      assert_text "Se aceitar: Atualizar TASK-0902"
      assert_text "Aceitar aplica o efeito; rejeitar pede um motivo."
      click_link "Abrir a proposta"
    end

    assert_current_path "/revisao/PROP-0901"
    assert_selector "h1", text: "Proposta PROP-0901"
    within("article[data-review-item=PROP-0901]") { assert_selector "h2", text: "Encomendar o forno novo leva 2h com a visita do fornecedor" }
    assert_text "reestimar o esforço"
    assert_selector "article[data-review-item=PROP-0901] input[name=effort]"
  end

  test "opens an item by a press anywhere on its row, and only ticks its circle by a press on it or beside it" do
    visit reviews_path
    row = find("li[data-review=PROP-0902]")
    box = row.find("[data-batch-box]")
    press_at(box, dx: 14)
    assert box.checked?
    assert_selector "li[aria-current=true][data-review=PROP-0901]"

    press_at(row, dx: (row.rect.width / 2) - 3)
    assert_selector "li[aria-current=true][data-review=PROP-0902] article"

    visit root_path
    needed = find("[data-need=ASK-0901]:not(article)")
    press_at(needed.find(".badge"))
    assert_current_path "/revisao/ASK-0901"
  end

  test "keeps the open item one card, its circle and its kind under those of the other rows" do
    visit reviews_path
    circle, kind = find("li[data-review=PROP-0902] [data-batch-box]").rect.x, find("li[data-review=PROP-0904] .badge").rect.x
    assert_in_delta kind, find("li[data-review=PROP-0902] .badge").rect.x, 1

    click_link "Incluir a vitrine nova no projeto da reforma"
    within("li[aria-current=true][data-review=PROP-0902]") do
      assert_in_delta circle, find("[data-batch-box]").rect.x, 1
      assert_in_delta kind, first(".badge").rect.x, 1
      assert_equal "0px", find("article").style("border-top-width")["border-top-width"]
    end
  end

  test "filters the queue to questions and opens the question's conversation" do
    visit reviews_path
    within("[data-review-filters]") { click_link "Perguntas" }

    assert_current_path "/revisao?tipo=perguntas"
    assert_selector "[data-review]", count: 2
    within("li[aria-current=true][data-review=ASK-0901]") do
      assert_equal [ "“caio-demo”", "“outra pessoa”", "“não sei”" ], all("[data-answer-option]").map { it.text.squish }
      click_link "Abrir a conversa"
    end

    assert_current_path "/revisao/ASK-0901"
    assert_selector "[data-conversation] ~ div [data-question-card]"
    # The card holds to the foot of the window, over the conversation in a short one, so where both rest is read at the page's end.
    ends, starts = page.evaluate_script(<<~JS)
      (() => {
        document.scrollingElement.scrollTop = document.scrollingElement.scrollHeight
        return [ document.querySelector("[data-conversation]").getBoundingClientRect().bottom, document.querySelector("[data-question-card]").getBoundingClientRect().top ]
      })()
    JS
    assert_operator ends, :<=, starts, "the question sits under the conversation"
    within("[data-question-card] li[data-option=free]") { assert_text "Outra coisa" }

    find("[data-steps] summary", text: "Consultou 1 registro").click
    within("[data-steps] li[data-context=SRC-0001]") { assert_text "não está no Brain" }
  end

  test "shows the agent's messages in a box and the owner's on the right" do
    question = questions(:empreiteiro)
    Current.set(presence: "owner") { question.reply("Acho que é o da obra vizinha.") }
    visit question_path(question.code)

    agent, owner = [ find("[data-message=agent]"), find("[data-message=owner] .b-theirs-box") ].map(&:rect)
    assert_operator owner.x, :>, agent.x, "the owner's bubble sits right"
    assert_operator agent.y + agent.height, :<=, owner.y
  end

  test "opens a door in place from its row's Ver payload, with its exact payload, no accept and only Rejeitar" do
    visit reviews_path

    within("li[data-review=PROP-0904]") { click_link "Ver conteúdo" }

    assert_current_path "/revisao?item=PROP-0904"
    within("li[aria-current=true][data-review=PROP-0904] article[data-gate=exact_payload]") do
      assert_selector "[data-payload]", text: "Abrir issue pública: Atalho para duplicar uma tarefa"
      assert_text "Sai da máquina: uma porta nunca é aceita com um clique nem em lote; aqui ela só pode ser rejeitada."
      assert_no_button "Aceitar"
      assert_selector "button", text: "Rejeitar"
    end
  end

  test "opens a duplicate pair in place, with its merge gate" do
    Current.set(presence: "owner") { Task.open(title: "Limpar o forno a lenha") }
    visit reviews_path(tipo: "duplicadas")

    within("li[aria-current=true]") do
      assert_selector "article[data-gate=merge]"
      assert_text "TASK-0001 (“Limpar o forno a lenha”) ↔ TASK-0901 (“Conferir o forno a lenha”)"
      assert_text "Unificar as duas tarefas, ou manter as duas."
    end
  end

  test "walks the queue with j and opens an item in place with Enter" do
    visit reviews_path

    send_keys "j", "j", "j"
    assert_selector "li[data-review=ASK-0901][data-selected]"
    send_keys :enter

    assert_current_path "/revisao?item=ASK-0901"
    assert_selector "li[aria-current=true][data-review=ASK-0901] article[data-gate=answer]"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the queue, a door's page and a question's page in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      PAGES.each do |path|
        visit path
        assert_selector "h1", count: 1
        assert_no_axe_violations
      end
    end
  end

  private
    # A press of the mouse at the middle of an element, or `dx` beside it, on whatever is there.
    def press_at(element, dx: 0)
      page.driver.browser.action.move_to(element.native, dx.to_i, 0).click.perform
    end
end

class ReviewsMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "fits the queue, a proposal and a question on a phone with nothing off the side" do
    Current.set(presence: "owner") { Task.open(title: "Limpar o forno a lenha") }

    [ reviews_path(tipo: "duplicadas"), *ReviewsTest::PAGES ].each do |path|
      visit path
      assert_selector "h1", count: 1
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, path
      assert_no_axe_violations
    end

    visit question_path("ASK-0901")
    card = find("[data-question-card]").rect
    assert_operator card.width, :<=, 390
  end
end
