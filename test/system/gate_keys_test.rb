require "application_system_test_case"

# No key approves a gate that he could not have read (keyboard.md §1, dialog_controller). ⌘↵ sends the form that opens one and is the gate's
# too, so two quick presses once merged two people with the plan never on screen. Every gate waits a second for a key, whichever opened it;
# a press that comes before does nothing and loses nothing, and a form's own ⌘↵ does not wait.
class GateKeysTest < ApplicationSystemTestCase
  include TestExtension

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  [ true, false ].each do |letters|
    test "merges nobody on ⌘↵ pressed twice, and does once the plan was there to read, with the letters #{letters ? "on" : "off"}" do
      acting_as(:owner) { Preference.current.set_letter_keys(letters) }
      visit new_person_merge_path("caio-demo")
      pick_who_stays
      send_twice
      assert_selector "dialog#gate-dialog[open][data-gate=confirm]"
      assert_selector "dialog#gate-dialog[open][data-dialog-read]"
      assert_nil people(:caio_demo).reload.merged_into

      until_answered { chord }
      assert_equal people(:heitor_demo), people(:caio_demo).reload.merged_into
    end
  end

  test "answers no question on ⌘↵ pressed twice" do
    visit question_path("ASK-0901")
    find("[data-free-answer] summary").click
    fill_in "Sua resposta, com as suas palavras", with: "é o irmão do caio-demo"
    send_twice
    until_read
    assert questions(:empreiteiro).reload.pending?
  end

  # The presses come from the page itself, a tenth of a second after the dialog opens, so no slow machine makes them late.
  test "holds each key, on every kind of gate, by a key or by the mouse" do
    gates = {
      settings_doors_path(porta: "backup") => -> { type "l" },
      run_path(runs(:queued_demo)) => -> { type "x" },
      person_path("caio-demo") => -> { page.execute_script("Turbo.visit(arguments[0])", new_settings_extension_activation_path("batches")) },
      settings_developer_mode_path => -> { click_on "Ligar o modo desenvolvedor" }
    }
    gates.each do |path, open|
      visit path
      find("main h1").click
      press_early
      open.call
      assert_selector "html[data-early]", visible: :all
      assert_equal "0", page.evaluate_script("document.documentElement.dataset.early"), "#{path}: a key approved what had just opened"
      until_read
      assert_selector "dialog[open]", count: 1
    end

    assert runs(:queued_demo).reload.queued?
    assert_not DoorSetting.exists?(door: "backup", enabled: true)
    assert_not Preference.current.developer_mode
  end

  test "waits again for one that comes back refused, and keeps what he typed" do
    visit settings_developer_mode_path
    click_on "Ligar o modo desenvolvedor"
    fill_in "Digite ok para confirmar", with: "talvez"
    until_read
    press_early "[data-gate-error]", "ok"
    chord
    assert_selector "html[data-early]", visible: :all
    assert_equal "0", page.evaluate_script("document.documentElement.dataset.early")
    assert_equal "ok", find_field("Digite ok para confirmar").value
    assert_not Preference.current.developer_mode

    until_read
    chord
    assert_selector "#toasts", text: "Modo desenvolvedor ligado"
  end

  test "sends a form's own ⌘↵ at once" do
    visit settings_profile_path(aba: "areas")
    find("main h1").click
    press_early
    type "n"
    assert_selector "html[data-early]", visible: :all
    assert_operator page.evaluate_script("Number(document.documentElement.dataset.early)"), :>, 0
    assert_no_selector "dialog[data-form-dialog][data-dialog-read]"
  end

  private
    def pick_who_stays
      find_field("Quem fica", match: :first).fill_in with: "Heitor"
      find("[role=listbox]:not([hidden]) [role=option]", text: "Heitor-demo").click
    end

    def type(key) = page.driver.browser.action.send_keys(key).perform
    def chord = page.driver.browser.action.key_down(:control).send_keys(:enter).key_up(:control).perform

    # The review's own, the second press before the plan was read. When the gate comes is the machine's, so the driver presses on, a tenth
    # of a second apart: some press meets it just open, and the last is still inside its second.
    def send_twice
      keys = page.driver.browser.action.key_down(:control).send_keys(:enter)
      7.times { keys.pause(duration: 0.1).send_keys(:enter) }
      keys.key_up(:control).perform
    end

    # As soon as `drawn` is in an open dialog: ⌘↵ and Ctrl+↵, `a`, and what ↵ and Space do on the button. Tells how many were sent.
    def press_early(drawn = "[data-dialog-target=submit]", typed = nil)
      page.execute_script(<<~JS, drawn, typed)
        const [ drawn, typed ] = arguments, html = document.documentElement
        delete html.dataset.early
        const seen = new MutationObserver(() => {
          const dialog = document.querySelector("dialog[open]")
          if (!dialog?.querySelector(drawn)) return
          seen.disconnect()
          setTimeout(() => {
            let sent = 0
            const count = (event) => { sent += 1; event.preventDefault(); event.stopImmediatePropagation() }
            const box = dialog.querySelector("input[name='gate[typed]']")
            if (typed) box.value = typed
            addEventListener("submit", count, true)
            for (const key of [ { key: "Enter", metaKey: true }, { key: "Enter", ctrlKey: true }, { key: "a" } ])
              dialog.querySelector("h2").dispatchEvent(new KeyboardEvent("keydown", { ...key, bubbles: true, cancelable: true }))
            const button = dialog.querySelector("[data-dialog-target=submit]")
            button.form.noValidate = true
            button.click()
            removeEventListener("submit", count, true)
            html.dataset.early = sent
          }, 100)
        })
        seen.observe(document, { subtree: true, childList: true, attributes: true })
      JS
    end
end
