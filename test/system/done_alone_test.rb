require "application_system_test_case"

# "O que o agente fez sozinho" in a real browser (D-03, P3-15): reached from Início and from the drawer, its rows walked
# by j/k with ↵ picking the closure below, and Desfazer taking a change back, in both themes; on a phone, by touch.
class DoneAloneTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    acting_as(:agent) do
      tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904")
      tasks(:centeio).close(evidence: evidences(:reuniao_obra), outcome: "Fornada de teste aprovada", prov: "observado", source: "SRC-0901")
    end
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  %w[ light dark ].each do |scheme|
    test "opens from Início and takes a change back with Desfazer, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      click_link "O agente fez 2 coisas sozinho hoje · ver e desfazer"

      assert_selector "h1", text: "O que o agente fez sozinho"
      assert_selector "header p", text: "Hoje · 2 ações · 2 em vigor"
      assert_selector "tbody tr", count: 2
      assert_selector "[data-signal-sources-off]",
        text: "Repositórios Git, Granola ou Google Agenda, pelo agente desligada: esse sinal parou de chegar, e o que ele fecharia vira proposta em Revisão."
      assert_no_axe_violations

      within("tbody tr:first-child") { click_button "Desfazer" }

      assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
      assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
      assert_selector "header p", text: "Hoje · 2 ações · 1 em vigor"
      assert tasks(:forno).reload.open?
      assert_no_axe_violations
    end
  end

  test "walks the rows with j and k, and ↵ shows the picked one's closure" do
    visit activity_done_alone_path
    assert_selector "[data-closure] h2", text: "Fechamento · TASK-0901"

    send_keys "j"
    send_keys "j"
    assert_selector "tbody tr:nth-child(2)[data-selected]"
    send_keys :enter

    assert_selector "[data-closure] h2", text: "Fechamento · TASK-0905"
    assert_selector "[data-closure] dd", text: "Fornada de teste aprovada"
    assert_selector "tbody tr:nth-child(2)[aria-current=true][data-selected]"
    assert_no_selector "tbody tr:nth-child(1)[data-selected]"

    send_keys "k"
    assert_selector "tbody tr:nth-child(1)[data-selected]"
    cursor, picked = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("main tbody tr")].map((row) => [getComputedStyle(row).outlineStyle, getComputedStyle(row).backgroundColor])
    JS
    assert_equal "solid", cursor.first, "the row the keys are on has an outline"
    assert_equal "none", picked.first, "the picked row has none of its own"
    assert_not_equal cursor.last, picked.last, "the picked row's background sets it apart"
  end

  test "opens from the drawer's foot" do
    click_button "Atividade"
    within("#activity") do
      assert_selector "tbody tr [data-activity-evidence]", text: "evidência: card movido para Concluído"
      click_link "O que o agente fez sozinho hoje"
    end

    assert_selector "h1", text: "O que o agente fez sozinho"
  end

  private
    def send_keys(*keys)
      page.driver.browser.action.send_keys(*keys).perform
    end
end

# On a phone there are no keys (E-21): the table scrolls sideways and Desfazer takes a touch.
class DoneAloneMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "takes a change back by touch" do
    visit activity_done_alone_path
    within("tbody tr:first-child") { click_button "Desfazer" }

    assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
    assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
    assert_selector "[data-signal-sources-off]", text: /Repositórios Git, Granola ou Google Agenda, pelo agente desligada/
    assert_no_axe_violations
  end

  # Every line of the row breaks inside the card at 390 px, and no word is split: each text node of the row renders in
  # client rects that end at or before the row card's right edge (P3-12b's phone test, by Range), and each word is one
  # rect. The mark once read "PR mesclado o" — the cell wrapped at a width past the card's visible edge, where the
  # table's fixed-width action cell pushed it.
  test "keeps every line and word of the row inside the card" do
    acting_as(:agent) do
      deliverables(:precos).mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
        outcome: "cardápio fechado", win: "Cardápio do novo ponto no forno", prov: "observado", source: "SRC-0904")
    end
    visit activity_done_alone_path

    check = page.evaluate_script(<<~JS)
      (function() {
        const row = document.querySelector("tbody tr");
        const card = row.closest(".overflow-x-auto") || row.closest("table").parentElement;
        const right = card.getBoundingClientRect().right;
        const out = { over: [], split: [] };
        const walker = document.createTreeWalker(row, NodeFilter.SHOW_TEXT);
        let node;
        while ((node = walker.nextNode())) {
          const range = document.createRange();
          range.selectNodeContents(node);
          for (const rect of range.getClientRects()) {
            if (rect.width > 0 && rect.right > right + 0.5) out.over.push(node.textContent.trim().slice(0, 40));
          }
          for (const match of node.textContent.matchAll(/\\S{4,}/g)) {
            const word = document.createRange();
            word.setStart(node, match.index);
            word.setEnd(node, match.index + match[0].length);
            if (word.getClientRects().length !== 1) out.split.push(match[0]);
          }
        }
        return { over: out.over, split: out.split };
      })()
    JS
    assert_empty check["over"], "a line of the row runs past the card: #{check['over'].inspect}"
    assert_empty check["split"], "a word of the row is split across lines: #{check['split'].inspect}"
  end
end
