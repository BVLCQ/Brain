require "application_system_test_case"

# The records' writes in a real browser (P3-10, K-03): a person edited with e, given aliases with a and merged into
# another with u through the confirm gate, then the merge undone from its toast; a decision added with n and superseded
# with s through the reason gate; a win edited with e. Every key presses a visible control; axe in both themes.
class RecordsWritesTest < ApplicationSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "edits a person with e, sending only what changed" do
    visit person_path("sonia-demo")
    focus_page
    press "e"

    assert_selector "dialog[open] h2", text: "Editar Sônia-demo"
    fill_in "Papel", with: "contadora externa e consultora"
    click_button "Salvar"

    assert_selector "#toasts", text: "Sônia-demo: salvo."
    assert_selector "h1", text: "Sônia-demo"
    assert_equal "contadora externa e consultora", people(:sonia_demo).reload.role
  end

  test "gives a person another alias with a, and warns of one another person answers to" do
    visit person_path("caio-demo")
    focus_page
    press "a"

    assert_selector "dialog[open] h2", text: "Apelidos de Caio-demo"
    fill_in "Acrescentar", with: "Caio-demo Obras, Chef-demo"
    press [ :control, :enter ]

    assert_selector "#toasts", text: "«Chef-demo» também é de marina-demo, heitor-demo"
    within("[data-profile]") { assert_text "Caio-demo Obras" }
  end

  test "merges a person into another with u, through the confirm gate, and takes it back with the toast's Desfazer" do
    visit person_path("caio-demo")
    focus_page
    press "u"

    assert_selector "dialog[open] h2", text: "Unificar Caio-demo com…"
    pick "Quem fica", "Heitor", "Heitor-demo"
    click_button "Unificar"

    within("dialog#gate-dialog[open]") do
      assert_text "Fica: “Heitor-demo” (heitor-demo)"
      assert_text "Viram apelidos: “Caio-demo”"
      until_read
      press "a"
    end

    assert_selector "h1", text: "Heitor-demo"
    assert_current_path "/pessoas/heitor-demo"
    within("[data-profile]") { assert_text "Caio-demo" }
    assert_equal people(:heitor_demo), people(:caio_demo).reload.merged_into

    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito"
    assert_nil people(:caio_demo).reload.merged_into
    visit person_path("caio-demo")
    assert_selector "h1", text: "Caio-demo"
  end

  test "adds a decision with n, and supersedes it with s through the reason gate" do
    visit decisions_path
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Nova decisão"
    fill_in "Decisão", with: "Abrir aos domingos só até o meio-dia"
    click_button "Registrar decisão"
    assert_selector "[data-decision-detail] h2", text: "Abrir aos domingos só até o meio-dia"

    focus_page
    press "s"
    assert_selector "dialog[open] h2", text: /Substituir DEC-/
    fill_in "Nova decisão", with: "Abrir aos domingos o dia todo"
    click_button "Substituir"

    within("dialog#gate-dialog[open]") do
      fill_in "Motivo", with: "o movimento de domingo cresceu"
      until_read
      press [ :control, :enter ]
    end

    assert_selector "[data-decision-detail] h2", text: "Abrir aos domingos o dia todo"
    assert_selector "li a.line-through", text: "Abrir aos domingos só até o meio-dia"
  end

  test "edits the win the address names with e" do
    visit win_path("WIN-0901")
    focus_page
    press "e"

    assert_selector "dialog[open] h2", text: "Editar WIN-0901"
    fill_in "Impacto", with: "Virou o carro-chefe do café da manhã"
    click_button "Salvar"

    assert_selector "#toasts", text: "Conquista WIN-0901 salva."
    within("article[data-win='WIN-0901']") { assert_text "Virou o carro-chefe do café da manhã" }
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on the records' dialogs and the identities in doubt in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      visit people_path
      assert_selector "[data-in-doubt]"
      assert_no_axe_violations

      [ edit_person_path("marina-demo"), edit_person_aliases_path("marina-demo"), new_person_merge_path("marina-demo"),
        new_decision_path, new_decision_supersession_path("DEC-0903"), edit_win_path("WIN-0901") ].each do |path|
        visit path
        assert_selector "dialog[open][data-form-dialog]"
        assert_no_axe_violations
      end
    end
  end

  private
    def focus_page
      find("main h1").click
    end

    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end

    def pick(label, text, option)
      find_field(label, match: :first).fill_in with: text
      find("[role=listbox]:not([hidden]) [role=option]", text: option).click
    end
end

# The records' dialogs at a phone's width (E-21): a sheet inside the screen with its submit reachable, no keys.
class RecordsWritesMobileTest < MobileSystemTestCase
  setup do
    travel_to Time.utc(2026, 12, 14, 15)
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens Unificar com… and Substituir by tapping, inside the screen" do
    visit person_path("caio-demo")
    click_link "Unificar com…"
    assert_selector "dialog[open] h2", text: "Unificar Caio-demo com…"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_operator page.evaluate_script("document.querySelector('dialog[open]').getBoundingClientRect().right"), :<=, 390, "the sheet fits the screen"
    assert find_button("Unificar").visible?

    visit decision_path("DEC-0903")
    click_link "Substituir"
    assert_selector "dialog[open] h2", text: "Substituir DEC-0903"
  end
end
