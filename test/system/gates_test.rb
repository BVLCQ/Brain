require "application_system_test_case"

# The gates in a real browser (P3-04; spec/04 §5, the owner's pick D of `portoes`): a gate opens as a dialog over the
# page the owner acted on, with a light dim; Esc cancels it and writes nothing, ⌘↵ submits it from its field, a wrong
# answer comes back beside its field, and the right one acts once. Typed consent is tried on developer mode, the real
# command that asks it, from its own screen (P8-06 moved the switch there from Extensões).
class GatesTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens the typed consent gate with m over Modo desenvolvedor, cancels it with Esc, then turns developer mode on with ok and ⌘↵" do
    visit settings_developer_mode_path
    focus_page
    press "m"

    within("dialog#gate-dialog[open][data-gate=typed_consent]") do
      assert_selector "h2", text: "Consentimento digitado"
      assert_selector "[data-gate-act]", text: "Ligar o modo desenvolvedor"
      assert_selector "[data-gate-preview]", text: /Nada sai da máquina/
    end
    assert_selector "h1", text: "Modo desenvolvedor"

    find_field("Digite ok para confirmar").send_keys :escape
    assert_no_selector "dialog#gate-dialog[open]"
    assert_not Preference.current.developer_mode

    focus_page
    press "m"
    field = find_field("Digite ok para confirmar")
    field.fill_in with: "OK"
    field.send_keys [ :control, :enter ]

    within("dialog#gate-dialog[open]") { assert_selector "[data-gate-error=typed]", text: "digite ok para confirmar. Nada mudou." }
    assert_not Preference.current.developer_mode

    field = find_field("Digite ok para confirmar")
    assert_equal "", field.value
    field.fill_in with: "ok"
    field.send_keys [ :control, :enter ]

    assert_selector "#toasts", text: "Modo desenvolvedor ligado"
    assert_selector "[data-developer-mode=on]"
    assert_no_selector "dialog#gate-dialog[open]"
    assert Preference.current.developer_mode
    assert_equal [ "owner", "ui", "settings.developer_mode_on" ], Approval.last.then { [ it.presence, it.via, it.command ] }
  end

  test "opens the gate by mouse and submits it with its button" do
    visit settings_developer_mode_path
    click_on "Ligar o modo desenvolvedor"

    within("dialog#gate-dialog[open]") do
      fill_in "Digite ok para confirmar", with: "ok"
      click_on "Ligar"
    end

    assert_selector "#toasts", text: "Modo desenvolvedor ligado"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA with the gate's dialog open in the #{scheme} theme, its refusal included" do
      emulate_color_scheme(scheme)
      visit settings_developer_mode_path
      click_on "Ligar o modo desenvolvedor"
      assert_selector "dialog#gate-dialog[open]"
      assert_no_axe_violations

      within("dialog#gate-dialog[open]") do
        fill_in "Digite ok para confirmar", with: "talvez"
        click_on "Ligar"
      end
      assert_selector "[data-gate-error=typed]"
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
