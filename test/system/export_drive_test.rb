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
end
