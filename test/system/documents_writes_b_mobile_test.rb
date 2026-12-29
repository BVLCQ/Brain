require "application_system_test_case"

# The news block and the writes of P3-12b at a phone's width (E-21): the caixa, the block and the note's dialog stay on
# the screen.
class DocumentsWritesBMobileSystemTest < MobileSystemTestCase
  include QuickNotes

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "keeps the caixa, the news block and the note's dialog on the screen" do
    visit documents_path
    assert_selector "[data-unseen] li"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations

    visit new_documents_note_path
    assert_selector "dialog[open][data-form-dialog]"
    assert_operator page.evaluate_script("document.querySelector('dialog[data-form-dialog] .modal-box, dialog[data-form-dialog]').getBoundingClientRect().right"), :<=, 390
    assert_no_axe_violations

    visit document_path("SRC-0905")
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390

    # A note whose first line is one long word, on its page and in its form.
    note = quick_note("fornoalenha" * 8)
    [ document_path(note), edit_document_note_path(note) ].each do |path|
      visit path
      assert_selector "[data-reader]", visible: :all
      assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, path
    end
    assert_operator page.evaluate_script("document.querySelector('dialog[data-form-dialog] .modal-box').getBoundingClientRect().right - innerWidth"), :<=, 0
    assert_no_axe_violations
  end

  # A title wraps between its words, never inside one (the inbox's rows shared the fault; #168's own scope stays there):
  # each word of a long title sits on one line, a Range around it with a single client rect, and nothing runs past the
  # viewport (never an exact width, only nothing past it).
  test "keeps every word of a long title whole in the news block, and the page on the screen" do
    acting_as(:owner) do
      Original.capture(io: StringIO.new("a vistoria inteira"),
        filename: "vistoria do imovel da esquina com a rua nova antes da reforma comecar.md")
    end

    visit documents_path
    assert_selector "[data-unseen] li", text: "vistoria do imovel"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
      page.evaluate_script("document.documentElement.clientWidth")

    counts = page.evaluate_script(<<~JS, %w[vistoria imovel esquina antes reforma comecar.md])
      (function(words) {
        const row = Array.from(document.querySelectorAll("[data-unseen] li")).find(function(li) { return li.textContent.indexOf(words[0]) >= 0; });
        const el = row && row.querySelector("a.min-w-0");
        const counts = [];
        const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
        let node;
        while ((node = walker.nextNode())) {
          for (const word of words) {
            let at = node.textContent.indexOf(word);
            while (at >= 0) {
              const range = document.createRange();
              range.setStart(node, at);
              range.setEnd(node, at + word.length);
              counts.push(range.getClientRects().length);
              at = node.textContent.indexOf(word, at + word.length);
            }
          }
        }
        return counts;
      })(arguments[0])
    JS
    assert counts.any?, "the title's words were not all found in the block"
    assert_equal [ 1 ], counts.uniq, "a word of the title is split across lines: #{counts.inspect}"
  end
end
