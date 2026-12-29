require "application_system_test_case"

# The writes of P3-12b in a real browser (the owner's picks B of `documentos` and C of `leitor`): the quick note with n,
# the discard behind its reason gate with x and Desfazer bringing it back, Marcar como visto with s and all the news
# with t over the "Novos, ainda não vistos" block. Every key presses a visible control; axe in both themes.
class DocumentsWritesBSystemTest < ApplicationSystemTestCase
  include QuickNotes

  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "writes the quick note with n, and it waits in the inbox and in the news" do
    visit documents_path
    focus_page
    press "n"

    assert_selector "dialog[open][data-form-dialog]"
    within "dialog[open]" do
      fill_in "Nota", with: "Forno a lenha custa 18% menos na instalação"
      click_button "Salvar nota"
    end

    assert_selector "#toasts", text: "na caixa de entrada: sua nota."
    assert_selector "[data-inbox] [data-document]", text: /nota-forno-a-lenha/
    assert_selector "[data-unseen] li", text: /nota-forno-a-lenha/
    assert_selector "main", text: / · 6 novos/
  end

  test "edits a note on its own page with e, and Desfazer gives the text back" do
    note = quick_note("Forno a lenha custa 18% menos")
    visit document_path(note)
    within("[data-reader]") { assert_text "Forno a lenha custa 18% menos" }
    focus_page
    press "e"

    within "dialog[open][data-form-dialog]" do
      assert_selector "h2", text: "Editar a nota #{note.code}"
      assert_field "Nota", with: "Forno a lenha custa 18% menos"
      fill_in "Nota", with: "Forno misto custa 9% menos"
      click_button "Salvar"
    end

    assert_selector "#toasts", text: "#{note.code} · nota editada."
    assert_selector "h1", text: /nota-forno-misto-custa-9-menos/
    within("[data-reader]") { assert_text "Forno misto custa 9% menos" }

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts", text: /Desfeito/, wait: 10
    within("[data-reader]") { assert_text "Forno a lenha custa 18% menos" }
    assert_equal "Forno a lenha custa 18% menos\n", note.reload.note_text
  end

  test "discards with a reason behind the gate with x, and Desfazer brings it back" do
    visit document_path("SRC-0905")
    focus_page
    press "x"

    within "dialog#gate-dialog[open]" do
      assert_selector "[data-gate-preview]", text: /SRC-0905/
      fill_in "Motivo", with: "manual repetido: o mesmo do forno antigo"
      click_button "Descartar"
    end

    assert_selector "#toasts", text: "descartado: saiu da caixa de entrada, com o motivo."
    assert_selector "main", text: /descartado: manual repetido/
    assert_equal "descartado", originals(:manual_forno).reload.status

    within "#toasts" do
      click_button "Desfazer"
    end
    assert_selector "#toasts", text: /Desfeito/, wait: 10
    assert_equal "inbox", originals(:manual_forno).reload.status
  end

  test "marks one seen with s, and the news block loses it" do
    visit documents_path
    assert_selector "[data-unseen] li", text: /SRC-0905/

    visit document_path("SRC-0905")
    focus_page
    press "s"

    assert_selector "#toasts", text: "SRC-0905 marcado como visto."
    assert_no_selector "form[action$='/visto']"

    visit documents_path
    assert_no_selector "[data-unseen] li", text: /SRC-0905/
    assert_selector "main", text: / · 4 novos/
  end

  test "marks all the news at once with t, and the block goes empty" do
    visit documents_path
    assert_selector "[data-unseen] li"
    focus_page
    press "t"

    assert_selector "#toasts", text: "5 novos marcados como vistos."
    assert_no_selector "[data-unseen]"
    assert_no_selector "form[action$='/vistos']"
    assert_selector "main", text: /originais\. Cada/
    assert_no_selector "main", text: /novos\./
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the caixa, the news block and the note's dialog in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit documents_path
      assert_selector "[data-unseen]"
      assert_no_axe_violations

      visit new_documents_note_path
      assert_selector "dialog[open][data-form-dialog]"
      assert_no_axe_violations

      visit document_path("SRC-0905")
      assert_selector "[data-reader]"
      assert_no_axe_violations

      visit edit_document_note_path(quick_note)
      assert_selector "dialog[open][data-form-dialog]"
      assert_no_axe_violations
    end
  end

  private
    def focus_page
      find("main h1").click
    end

    def press(*keys)
      page.driver.browser.action.send_keys(*keys).perform
    end
end
