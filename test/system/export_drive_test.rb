require "application_system_test_case"

# An export's page (P6-03d; spec/04 §4) in a real browser: what would leave, line by line, his two controls and their keys, the
# dialog with the exact payload, and what the page says once it is there. The agent is the fake one: nothing reaches a Google.
class ExportDriveTest < ApplicationSystemTestCase
  include FakeDocs

  setup do
    open_the_drive
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows the exact text, sends it with e and his yes in the dialog, and then leads to the document" do
    export = to_drive("O forno novo")
    %w[ dark light ].each do |scheme|
      emulate_color_scheme(scheme)
      visit export_path(export)
      assert_selector "h1", text: "Exportação #{export.code}"
      assert_selector "[data-payload]", text: "# O forno novo"
      assert_no_axe_violations
    end

    find("main h1").click
    send_keys "e"
    within("dialog#gate-dialog[open][data-gate=exact_payload]") do
      assert_text "um documento novo na pasta #{FakeDocs::FOLDER_ID}"
      assert_text "# O forno novo"
      assert_equal 0, runs_of_the_agent
      click_on "Enviar exatamente isto"
    end
    assert_selector "[data-standing]", text: "A caminho do Drive."

    Run.where(kind: "export_send").sole.execute_now
    visit export_path(export)
    assert_selector "[data-standing]", text: "Está no Drive"
    assert_link "Abrir o documento", href: "https://docs.google.com/document/d/#{docs.keys.sole}/edit"
    assert_no_selector "[data-command=export-send]"
  end

  test "leaves Revisão with x, and comes back with Desfazer" do
    export = to_drive("Um")
    visit reviews_path(tipo: "exportacoes", item: export.code)
    assert_selector "[data-review-item=#{export.code}] [data-command=export-send]"
    assert_link "Abrir a exportação", href: export_path(export)
    find("main h1").click
    send_keys "x"

    assert_selector "#toasts", text: "#{export.code}: não vai ao Drive."
    assert_not_predicate fresh(export), :waiting?
    within("#toasts") { click_button "Desfazer" }
    assert_selector "[data-review-item=#{export.code}]"
    assert_predicate fresh(export), :waiting?
  end
end

class ExportDriveMobileTest < MobileSystemTestCase
  include FakeDocs

  test "says how the last send ended and what is on the Doc, with nothing off the side" do
    open_the_drive
    send_it(to_drive("Um"))
    doc.merge!(revision: "a-mão", text: "à mão")
    send_it(export = to_drive("Dois #{"palavra-sem-fim" * 20}"))
    visit dev_session_path
    assert_selector "h1", text: "Início"

    visit export_path(export)
    assert_selector "[data-last-run]", text: "não está como o Brain o deixou"
    assert_selector "[data-note]", text: "alguém o editou"
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    assert_no_axe_violations
  end

  test "reads a long document with a very long line to its end, on the page and in the dialog, with wide letters too" do
    open_the_drive
    acting_as(:owner) { 40.times { |n| Project.find_by!(code: "PROJ-91").plan_deliverable(title: "Entregável #{n}", reason: "teste") } }
    export = to_drive("Forno #{"semespaço" * 60}")
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit export_path(export)
    assert_document_fits "[data-payload]"

    click_on "Enviar ao Drive"
    assert_selector "dialog#gate-dialog[open]"
    assert_document_fits "dialog [data-gate-payload]"
    assert_no_axe_violations
  end

  private
    # Its last line is reached by scrolling the box alone, and nothing runs past the screen or is cut inside the box.
    def assert_document_fits(box)
      assert_page_settled
      %w[ normal 0.12em ].each do |spacing|
        page_width, inner, seen = page.evaluate_script(<<~JS, box, spacing)
          ((name, spacing) => {
            const letters = new CSSStyleSheet()
            letters.replaceSync(`* { letter-spacing: ${spacing} !important; transition: none !important }`)
            document.adoptedStyleSheets.push(letters)
            const box = document.querySelector(name), last = [ ...box.querySelectorAll("li") ].findLast((line) => line.textContent.trim())
            box.scrollTop = box.scrollHeight
            const answer = [ document.documentElement.scrollWidth, box.scrollWidth - box.clientWidth, last.getBoundingClientRect().bottom <= box.getBoundingClientRect().bottom + 1 ]
            document.adoptedStyleSheets.pop()
            return answer
          })(arguments[0], arguments[1])
        JS
        assert_operator page_width, :<=, 390, spacing
        assert_equal [ 0, true ], [ inner, seen ], spacing
      end
    end
end
