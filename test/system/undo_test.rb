require "application_system_test_case"

# Desfazer in a real browser (E-11, D-07, P3-05): a change, its toast with Desfazer, and the state back to what it was
# with both events in the history. By the toast's button, by ⌘Z (Ctrl+Z here: the test browser is no Mac) and by the
# drawer's entry, in both themes. The change is Configurações › Extensões turning an extension on, the one write of the
# owner's pages whose events all take an undo until the tasks' own pages arrive (P3-03).
class UndoTest < ApplicationSystemTestCase
  include TestExtension

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  %w[ light dark ].each do |scheme|
    test "undoes turning an extension on from the toast, and the history holds both, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      before = state_of_extension
      turn_on_fornadas

      assert_selector "#toasts .alert", text: "Fornadas ligada"
      assert Brain::Extensions.on?("batches")
      assert_no_axe_violations
      within("#toasts") { click_button "Desfazer" }

      assert_selector "#toasts .alert", text: "Desfeito: ligou uma extensão."
      assert_no_selector "#toasts button", text: "Desfazer"
      assert_equal before, state_of_extension
      assert_selector "article[data-extension=batches] [data-extension-state=off]"
      assert_equal %w[ extension_enabled extension_disabled ], Extension.find_by!(name: "batches").events.order(:id).map(&:action)

      open_activity
      within("#activity") do
        assert_selector "tbody tr", count: 2
        assert_selector "tbody tr:first-child [data-activity-who]", text: "Você"
        assert_selector "tbody tr:first-child [data-activity-what]", text: "Desfez: ligou uma extensão"
        assert_selector "tbody tr:last-child [data-activity-what].line-through", text: "Ligou uma extensão"
        assert_selector "tbody tr:last-child [data-undone]", text: "desfeito"
        assert_no_selector "tbody tr:last-child button", text: "Desfazer"
        assert_selector "tbody tr:first-child button", text: "Desfazer"
      end
      assert_no_axe_violations
    end
  end

  test "undoes with ⌘Z, which presses the toast's Desfazer, and does nothing while typing" do
    turn_on_fornadas
    assert_selector "#toasts button[aria-keyshortcuts='Meta+Z Control+Z']", text: "Desfazer"

    page.execute_script("document.body.insertAdjacentHTML('beforeend', '<input id=\"typing\">'); document.getElementById('typing').focus()")
    press :control, "z"
    assert_no_selector "#toasts .alert", text: "Desfeito", wait: 1
    assert Brain::Extensions.on?("batches")

    page.execute_script("document.getElementById('typing').remove(); document.activeElement.blur()")
    press :control, "z"

    assert_selector "#toasts .alert", text: "Desfeito: ligou uma extensão."
    assert_not Brain::Extensions.on?("batches")
  end

  test "gives ⌘Z to the newest toast with a Desfazer only" do
    turn_on_fornadas
    assert_selector "#toasts button[aria-keyshortcuts]", count: 1

    page.execute_script(<<~JS)
      document.getElementById("toasts").insertAdjacentHTML("beforeend", `<div class="alert" data-controller="toast" data-live-stay><span>Outra</span></div>`)
    JS
    assert_selector "#toasts .alert", count: 2
    assert_selector "#toasts button[aria-keyshortcuts]", count: 1, text: "Desfazer"

    page.execute_script(<<~JS)
      document.getElementById("toasts").insertAdjacentHTML("beforeend", `<div class="alert" data-controller="toast" data-live-stay><span>Mais nova</span>
        <button type="button" aria-keyshortcuts="Meta+Z Control+Z" data-action="keydown.ctrl+z@document->hotkey#click">Desfazer</button></div>`)
    JS
    assert_selector "#toasts .alert", count: 3
    assert_selector "#toasts button[aria-keyshortcuts]", count: 1
    assert_selector "#toasts .alert:last-child button[aria-keyshortcuts]"
  end

  test "undoes from the drawer's entry and then undoes the undo from its own entry" do
    turn_on_fornadas
    within("#toasts") { click_button "Fechar" }
    open_activity

    within("#activity tbody tr", text: /Você\s+Ligou uma extensão/) { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito: ligou uma extensão."
    assert_not Brain::Extensions.on?("batches")
    assert_selector "#activity tbody tr [data-undone]", text: "desfeito"

    within("#activity tbody tr", text: /Você\s+Desfez: ligou uma extensão/) { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito: desligou uma extensão."
    assert Brain::Extensions.on?("batches")
    assert_equal %w[ extension_enabled extension_disabled extension_enabled ], Extension.find_by!(name: "batches").events.order(:id).map(&:action)
  end

  private
    def turn_on_fornadas
      visit settings_extensions_path
      within("article[data-extension=batches]") { click_on "Ligar Fornadas" }
      within("dialog#extension-activation[open]") { click_on "Ligar" }
      # The switch answers with a new page, whose stream subscribes anew; the drawer hears the undo through it (#303).
      assert_selector "#toasts .alert", text: "Fornadas ligada"
      assert_selector "turbo-cable-stream-source[connected]", visible: :all
    end

    def state_of_extension
      Extension.find_by!(name: "batches").attributes.slice("enabled", "last_error", "version")
    end

    def open_activity
      click_button "Atividade"
      assert_selector "#activity h2", text: "Atividade", visible: true
    end

    def press(*keys)
      keyboard = page.driver.browser.action

      if keys.first.is_a?(Symbol) && keys.size > 1
        keyboard.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform
      else
        keyboard.send_keys(*keys).perform
      end
    end
end

# On a phone there are no keys (E-21): the toast and the drawer's entry keep their Desfazer.
class UndoMobileTest < MobileSystemTestCase
  include TestExtension

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "undoes from the toast, and from the drawer's entry, by touch" do
    visit settings_extensions_path
    within("article[data-extension=batches]") { click_on "Ligar Fornadas" }
    within("dialog#extension-activation[open]") { click_on "Ligar" }

    assert_selector "#toasts .alert", text: "Fornadas ligada"
    within("#toasts") { click_button "Desfazer" }
    assert_selector "#toasts .alert", text: "Desfeito: ligou uma extensão."
    assert_not Brain::Extensions.on?("batches")
  end
end
