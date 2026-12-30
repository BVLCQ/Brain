require "application_system_test_case"

# "O que o agente fez sozinho" in a real browser (D-03, P3-15): reached from Início and from the drawer, its rows walked
# by j/k with ↵ picking the closure below, and Desfazer taking a change back, in both themes; on a phone, by touch.
class DoneAloneTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    Source.create!(kind: "jira", key: "jira-reforma", window: "2d")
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
      assert_selector "[data-signals-stopped]", text: "Jira (card movido para Concluído)"
      assert_no_axe_violations

      within("tbody tr:first-child") { click_button "Desfazer" }

      assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
      assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
      assert_selector "header p", text: "Hoje · 2 ações · 1 em vigor"
      assert tasks(:forno).reload.open?
      assert_no_axe_violations
    end
  end

  test "sizes the columns to their content at a desktop width, as the auto layout does" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit activity_done_alone_path

    widths = page.evaluate_script(
      "Array.from(document.querySelectorAll('tbody tr:first-child td')).map(function(td) { return Math.round(td.getBoundingClientRect().width); })")
    assert widths.uniq.size > 1, "the columns came out equal (#{widths.inspect}): the phone's fixed layout leaked past it"
    assert_operator widths.first, :<, widths.second, "the time column stays the narrow one: #{widths.inspect}"
    assert_operator widths.second, :>, widths.third, "the action column stays the wide one: #{widths.inspect}"
  end

  # A record's code stands at the end of its sentence, never beside it (the phone's test of the same name says why).
  test "keeps a record's code at the end of its sentence" do
    acting_as(:agent) do
      deliverables(:precos).mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
        outcome: "cardápio fechado", win: "Cardápio do novo ponto no forno", prov: "observado", source: "SRC-0904")
    end
    visit activity_done_alone_path

    assert_code_at_the_end_of_its_sentence(1440)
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

# On a phone there are no keys (E-21): each line's parts stand in one column and Desfazer takes a touch.
class DoneAloneMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    Source.create!(kind: "jira", key: "jira-reforma", window: "2d")
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "takes a change back by touch" do
    visit activity_done_alone_path
    within("tbody tr:first-child") { click_button "Desfazer" }

    assert_selector "#toasts .alert", text: "Desfeito: fechou TASK-0901."
    assert_selector "tbody tr:first-child [data-undone]", text: "desfeito"
    assert_selector "[data-signals-stopped]", text: "Jira (card movido para Concluído)"
    assert_no_axe_violations
  end

  # Every line of the row breaks inside the card, and no word splits whole: each text node of the row renders in
  # client rects that end at or before the row card's right edge (P3-12b's phone test, by Range); a word may not
  # straddle two lines unless it only broke after one of its hyphens ("claude-code" may, a record's code may not —
  # the code is a no-wrap span in the row). Measured at 390 and again at 360, for wider phone fonts.
  test "keeps every line and word of the rows inside the card" do
    acting_as(:agent) do
      deliverables(:precos).mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
        outcome: "cardápio fechado", win: "Cardápio do novo ponto no forno", prov: "observado", source: "SRC-0904")
    end
    visit activity_done_alone_path

    at_phone_widths do |width|
      check = page.evaluate_script(format(TextFit::TEXT_FIT_JS, "tbody".to_json, ".overflow-x-auto".to_json, ".overflow-x-auto".to_json))
      assert_empty check["over"], "at #{width} px a line of a row runs past the card: #{check['over'].inspect}"
      assert_empty check["split"], "at #{width} px a word of a row is split across lines: #{check['split'].inspect}"
    end
  end

  # The hour, what was done, its evidence and Desfazer stand one under the other, under no header, each as wide as the card
  # but for its margin (#396): Desfazer touched the card's edge and the evidence wrapped in a column of its own.
  test "stands each line's parts in one column, with Desfazer clear of the card's edge" do
    acting_as(:agent) { deliverables(:precos).mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado", prov: "observado", source: "SRC-0904") }
    visit activity_done_alone_path
    assert_selector "tbody tr", count: 2
    assert_no_selector "thead"

    at_phone_widths do |width|
      assert_one_column "at #{width} px"
      with_wide_letters(TextFit::SPACED_LETTERS) { assert_one_column "at #{width} px, letters 0.12em wider" }
    end
    assert_rows_fit "main"
  end

  # A word longer than its line (a repository's, an agent's name) breaks inside it, never under Desfazer, and the button and
  # what stands in its place after the undo stay whole in the card.
  test "breaks a long repository and a long name inside the card, and keeps Desfazer whole" do
    merged = Evidence.create!(kind: "pr_merged", details: { "repository" => "receitas-demo", "pr" => "reformadacozinhaedobalcaodagaleria#7", "branch" => "main" })
    Current.set(presence: "agent", actor_name: "assistentedapadariaedaconfeitaria") do
      deliverables(:precos).mark("feito", signal: merged, how: "o PR do cardápio foi mesclado",
        outcome: "cardápio fechado", win: "Cardápio do novo ponto no forno", prov: "observado", source: "SRC-0904")
    end
    visit activity_done_alone_path
    assert_selector "tbody tr:last-child", text: "reformadacozinhaedobalcaodagaleria"

    assert_rows_apart "tbody tr:last-child button"
    with_wide_letters { assert_rows_apart "tbody tr:last-child button" }
    within("tbody tr:last-child") { click_button "Desfazer" }
    assert_rows_apart "tbody tr:last-child [data-undone]"
    with_wide_letters { assert_rows_apart "tbody tr:last-child [data-undone]" }
  end

  # A record's code stands at the end of its sentence, never beside it. The line is a link laid out as a box for its
  # touch height; with the code's no-wrap span a second thing in that box, the browser lays it beside the sentence, level
  # with its middle on a phone (and glued to its last word on a wide screen). Measured at 390 and again at 360.
  test "keeps a record's code at the end of its sentence" do
    acting_as(:agent) do
      deliverables(:precos).mark("feito", signal: evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
        outcome: "cardápio fechado", win: "Cardápio do novo ponto no forno", prov: "observado", source: "SRC-0904")
    end
    visit activity_done_alone_path

    at_phone_widths do |width|
      assert_code_at_the_end_of_its_sentence(width)
    end
  end

  private
    def assert_one_column(where)
      rows = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("main tbody tr")].map((row) => {
          const card = row.closest(".overflow-x-auto").getBoundingClientRect()
          const cells = [...row.cells].map((cell) => cell.getBoundingClientRect())
          return { lefts: cells.map((cell) => Math.round(cell.left - card.left)), rights: cells.map((cell) => Math.round(card.right - cell.right)),
            under: cells.slice(1).every((cell, index) => cell.top >= cells[index].bottom), press: Math.round(card.right - row.querySelector("button").getBoundingClientRect().right) }
        })
      JS
      assert_equal 2, rows.size
      rows.each do |row|
        assert_equal [ 4, 1, 1 ], [ row["lefts"].size, row["lefts"].uniq.size, row["rights"].uniq.size ], "#{where}: #{row}"
        assert row["under"], "#{where}: each part is under the one before it"
        assert_operator [ *row["lefts"], *row["rights"], row["press"] ].min, :>=, 12, "#{where}: #{row}"
      end
    end

    def assert_rows_apart(last)
      assert_selector last
      at_phone_widths do |width|
        check = page.evaluate_script(format(TextFit::TEXT_FIT_JS, "tbody".to_json, ".overflow-x-auto".to_json, ".overflow-x-auto".to_json))
        assert_empty check["over"], "at #{width} px a line of a row runs past the card"
        assert_empty check["overlap"], "at #{width} px two texts of the rows meet"
        spills = page.evaluate_script(%([...document.querySelectorAll("tbody td")].filter((cell) => [...cell.querySelectorAll("*")].some((part) => part.getBoundingClientRect().right > cell.getBoundingClientRect().right + 0.5)).map((cell) => cell.innerText)))
        assert_empty spills, "at #{width} px what a cell holds stays in its column"
        ends, card = page.evaluate_script(%([ document.querySelector(#{last.to_json}).getBoundingClientRect().right, document.querySelector(".overflow-x-auto").getBoundingClientRect().right ]))
        assert_operator ends, :<=, card, "at #{width} px the last column stands whole in the card"
      end
    end
end

# Shared by the two classes above: the row's code is on its sentence's last line, with a space before it, or on the
# line after it; never level with an earlier line, and never touching the word before it.
module CodeAtTheEndOfItsSentence
  def assert_code_at_the_end_of_its_sentence(width)
    place = page.evaluate_script(<<~'JS')
      (function() {
        const line = [...document.querySelectorAll("[data-activity-line]")].find((it) => /PROJ-\d+\.\d+/.test(it.textContent));
        const chip = line.querySelector("span.whitespace-nowrap");
        const walker = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
        let node, before;
        while ((node = walker.nextNode())) {
          if (chip.contains(node)) break;
          if (node.textContent.trim()) before = node;
        }
        const words = [...before.textContent.matchAll(/\S+/g)];
        const lastWord = words[words.length - 1];
        const word = document.createRange();
        word.setStart(before, lastWord.index);
        word.setEnd(before, lastWord.index + lastWord[0].length);
        const last = word.getClientRects()[0];
        const box = chip.getBoundingClientRect();
        return { lastTop: last.top, lastRight: last.right, chipTop: box.top, chipLeft: box.left, text: line.textContent };
      })()
    JS

    assert_match(/\bPROJ-\d+\.\d+\z/, place["text"].strip, "the code is the last word of the sentence: #{place['text'].inspect}")
    assert_operator place["chipTop"], :>=, place["lastTop"] - 4, "at #{width} px the code stands beside the sentence, level with an earlier line"
    return unless (place["chipTop"] - place["lastTop"]).abs < 4

    assert_operator place["chipLeft"] - place["lastRight"], :>=, 2, "at #{width} px the code is glued to the word before it"
  end
end

DoneAloneTest.include CodeAtTheEndOfItsSentence
DoneAloneMobileTest.include CodeAtTheEndOfItsSentence
