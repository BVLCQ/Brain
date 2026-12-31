require "application_system_test_case"

# The keys of one letter off (Atalhos, WCAG 2.1.4, P10-02c), in a real browser: no script of the page hears one, whatever the layout
# that wrote it; what he types, Tab, Enter, Esc, the arrows, Space and what goes with ⌘ or Ctrl go on; and it holds in the page he
# is on, in one already open, and under an open dialog.
class LetterKeysSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "turns them off by the keyboard, obeys at once, and turns them on again the same way" do
    visit settings_number_keys_path
    until_answered { press_switch :space }
    assert_selector "#toasts", text: "Teclas de uma letra desligadas."
    assert_selector "[data-command=letter-keys][aria-checked=false]"

    focus_title
    %w[ 2 ` ? q ].each { send_keys it }
    assert_nothing_opened settings_number_keys_path
    assert_equal [ "Esc", with_mod("K"), with_mod("Z") ].sort, keycaps.sort, "Shift shows only what acts: Voltar, Ir para… and the toast's Desfazer"

    click_button "Atalhos desta página"
    within("dialog#cheatsheet") do
      assert_selector "li[data-keyshortcuts]", count: 3
      assert_selector "li[data-keyshortcuts]", text: "Voltar para Início"
      assert_selector "li[data-keyshortcuts]", text: "Ir para…"
      assert_selector "li[data-keyshortcuts]", text: "Desfazer"
      assert_text "As teclas de uma letra estão desligadas."
    end
    send_keys :escape
    assert_no_selector "dialog[open]"

    until_answered { press_switch :enter }
    assert_selector "[data-command=letter-keys][aria-checked=true]"
    focus_title
    assert_includes keycaps, "?"
    send_keys "?"
    assert_selector "dialog#cheatsheet[open]"
    send_keys :escape
    assert_no_selector "dialog[open]"
    send_keys :escape
    assert_selector "h1", text: "Início"
    send_keys "2"
    assert_selector "h1", text: "Tarefas"
  end

  test "takes the letters from a list and leaves it the arrows, Enter and what goes with Ctrl" do
    letters_off
    visit tasks_path(vista: "lista")
    assert_selector "tr[data-card][data-selected]"
    first, second = all("tr[data-card]").first(2).map { it["data-card"] }
    execute_script("document.querySelector('tr[data-card][data-selected]').focus()")

    send_keys "j"
    assert_selector "tr[data-card='#{first}'][data-selected]"
    send_keys :down
    assert_selector "tr[data-card='#{second}'][data-selected]"

    click_button "Atalhos desta página"
    find("dialog#cheatsheet summary").click
    within("dialog#cheatsheet") do
      assert_text "Nenhuma tecla só desta página age agora."
      assert_no_text "Esta página não tem teclas próprias."
      assert_text "↓ / ↑"
      assert_no_text "j / k"
      assert_text "andar na lista não tem botão", count: 1
    end
    send_keys :escape
    assert_no_selector "dialog[open]"

    send_keys [ :control, "k" ]
    assert_selector "#jump-query:focus"
    send_keys "j2?"
    assert_field "jump-query", with: "j2?"
    send_keys :escape
    assert_no_selector "dialog[open]"
  end

  test "lets no script hear a character, by any layout, and lets everything else through" do
    letters_off
    visit tasks_path
    hear

    { "n" => {}, "N" => { shiftKey: true }, "1" => { shiftKey: true, code: "Digit1" }, "&" => { code: "Digit1" }, "?" => { shiftKey: true }, "/" => {}, "`" => {}, "ç" => {},
      "é" => {}, "[" => { ctrlKey: true, altKey: true, modifierAltGraph: true }, "˜" => { altKey: true }, "١" => {}, "😀" => {} }.each do |key, held|
      assert_empty heard(key, held), "#{key} #{held}"
    end
    { "Tab" => {}, "Enter" => {}, "Escape" => {}, "ArrowDown" => {}, " " => {}, "Shift" => { shiftKey: true }, "F2" => {}, "Dead" => {}, "Process" => { isComposing: true },
      "k" => { ctrlKey: true }, "z" => { metaKey: true }, "x" => { metaKey: true, altKey: true, modifierAltGraph: true } }.each do |key, held|
      assert_equal [ key ], heard(key, held), "#{key} #{held}"
    end

    letters_on
    visit tasks_path
    hear
    assert_equal [ "y" ], heard("y", {})
  end

  test "leaves what he types in a field alone, a composition too" do
    letters_off
    visit new_task_path
    assert_selector "dialog[open]"
    field = find("dialog[open] textarea, dialog[open] input[type=text]:not([role=combobox])", match: :first)
    hear
    field.send_keys "n1?"
    assert_equal "n1?", field.value
    assert_equal %w[ n 1 ? ], evaluate_script("window.heard").reject { it == "Shift" }
    assert_equal [ "か" ], heard("か", { isComposing: true }, field)
  end

  test "reaches a page that was already open, and the dialog open over it" do
    visit settings_doors_path(porta: "backup")
    focus_title
    send_keys "l"
    assert_selector "dialog#gate-dialog[open] [data-command=gate-submit] kbd", text: "a"
    find("dialog#gate-dialog h2").click

    until_refreshed { letters_off }
    assert_selector "body[data-letter-keys=off]"
    assert_no_selector "dialog#gate-dialog [data-command=gate-submit] kbd"
    assert_empty keycaps & [ "a" ]
    until_read
    hear
    send_keys "a"
    assert_empty evaluate_script("window.heard")
    assert_selector "dialog#gate-dialog[open]"
    assert_not DoorSetting.exists?(door: "backup", enabled: true)

    until_answered { send_keys [ :control, :enter ] }
    assert_no_selector "dialog#gate-dialog"
    assert DoorSetting.exists?(door: "backup", enabled: true)

    until_refreshed { letters_on }
    assert_selector "body:not([data-letter-keys])"
    focus_title
    send_keys "?"
    assert_selector "dialog#cheatsheet[open]"
  end

  test "gives a part that stays through the refresh its keys back, and takes them, with what he typed in it" do
    letters_off
    visit "/configuracao/planejamento"
    choose "Fazer à mão"
    fill_in "Título do objetivo", with: "Encomendas para festas"
    focus_title
    keys = -> { evaluate_script("[...document.querySelectorAll('#setup-ways input, #setup-tree-add, [data-command=setup-tree]')].map((it) => it.getAttribute('aria-keyshortcuts'))") }
    assert_equal [ nil ] * 5, keys.call

    until_refreshed { letters_on }
    assert_equal %w[ d s f n c ].sort, keys.call.compact.sort
    assert_equal "Encomendas para festas", find_field("Título do objetivo").value
    before = all("[data-field=title]").size
    send_keys "n"
    assert_selector "[data-field=title]", count: before + 3 # a goal, its project and its deliverable, once
    focus_title
    send_keys "d"
    assert_selector "#setup-ways input:checked[id^=way-]", visible: :all
    assert_no_selector "#way-mao:checked", visible: :all

    until_refreshed { letters_off }
    assert_equal [ nil ] * 5, keys.call
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core on Atalhos and the sheet with the letters off, in the #{scheme} theme" do
      letters_off
      emulate_color_scheme(scheme)
      visit settings_number_keys_path
      assert_no_axe_violations
      click_button "Atalhos desta página"
      assert_selector "dialog#cheatsheet [data-letter-keys-note]"
      assert_no_axe_violations
    end
  end

  private
    def letters_off = acting_as(:owner) { Preference.current.set_letter_keys(false) }
    def letters_on = acting_as(:owner) { Preference.current.set_letter_keys(true) }

    def send_keys(key) = key.is_a?(Array) ? chord(*key) : page.driver.browser.action.send_keys(key).perform
    def chord(held, key) = page.driver.browser.action.key_down(held).send_keys(key).key_up(held).perform
    def focus_title = find("main h1").click

    # Tab reaches it, from the control before it. A click on the title does not always say where Tab starts.
    def press_switch(key)
      execute_script("arguments[0].focus()", find_button("Atalhos desta página"))
      send_keys :tab
      assert_selector "[data-command=letter-keys]:focus"
      send_keys key
    end

    def assert_nothing_opened(path)
      assert_current_path path
      assert_no_selector "dialog[open]"
      assert_not evaluate_script("document.getElementById('activity-toggle').checked")
    end

    def with_mod(key) = evaluate_script("/Mac/.test(navigator.platform)") ? "⌘#{key}" : "Ctrl+#{key}"

    def keycaps
      page.driver.browser.action.key_down(:shift).perform
      assert_selector "[data-keycaps-target=layer]:not([hidden])", visible: :all
      all(".b-keycap", visible: :all).map { it.text(:all) }
    ensure
      page.driver.browser.action.key_up(:shift).perform
    end

    # A listener of the page's own, as an extension's script would have.
    def hear
      execute_script("window.heard = []; document.addEventListener('keydown', (event) => window.heard.push(event.key), true)")
    end

    def heard(key, held, target = find("body"))
      evaluate_script(<<~JS, key, held, target)
        ((key, held, target) => {
          window.heard = []
          target.dispatchEvent(new KeyboardEvent("keydown", { key, ...held, bubbles: true, cancelable: true }))
          return window.heard
        })(arguments[0], arguments[1], arguments[2])
      JS
    end
end
