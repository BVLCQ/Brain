require "application_system_test_case"

# Configurações writes, part B, in a real browser (P3-13): a shift added on Rotina and seen on the day's line, a source
# added with n, a door turned on with l through the confirm gate, and the theme set from Aparência; each page and form
# in both themes with axe, and at a phone's width.
class SettingsWritesBSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "adds a shift for a run of days on Rotina, and the day's line shows it" do
    visit settings_routine_path
    within("[data-shift-form]") do
      select "seg a sex", from: "Dias"
      # A Time, not a string: Capybara sets a time field's value from a Time, but types a string's keys, and CI's
      # Chromium (en-US, a 12-hour field) reads "12:00" typed over the preset "08:00 AM" as 00:00.
      fill_in "Começa", with: Time.utc(2026, 12, 14, 12, 0)
      fill_in "Termina", with: Time.utc(2026, 12, 14, 16, 0)
      click_button "Acrescentar turno"
    end

    assert_selector "#toasts", text: "5 turnos 12:00–16:00 acrescentados."
    assert_selector "[data-day-line='3'] [data-covered]", count: 8
    assert_equal 7, Shift.count
  end

  test "adds a source with n, and turns a door on with l through the confirm gate" do
    visit settings_sources_path
    focus_page
    press "n"
    assert_selector "dialog[open] h2", text: "Nova fonte"
    select "Slack", from: "Tipo"
    fill_in "Nome curto", with: "slack-padaria"
    press [ :control, :enter ]
    assert_selector "#toasts", text: "Fonte slack-padaria na lista."
    assert_selector "[data-source-group=slack] [data-source=slack]", text: "slack-padaria"

    visit settings_doors_path(porta: "backup")
    focus_page
    press "l"
    assert_selector "dialog#gate-dialog[open]", text: "Cada envio por ela ainda espera a sua aprovação do conteúdo exato."
    press "a"
    assert_selector "#toasts", text: "Backup ligada."
    assert DoorSetting.find_by!(door: "backup").enabled
  end

  test "sets the dark theme from Aparência, kept on every page" do
    emulate_color_scheme("light")
    visit settings_appearance_path
    within("[data-theme-card=dark]") { click_button "Usar" }

    assert_selector "#toasts", text: "Tema: escuro."
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")
    visit root_path
    assert_equal "brain-dark", page.evaluate_script("document.documentElement.dataset.theme")
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Rotina, Fontes, Repositórios, Portas, Aparência and the source's forms, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      source = acting_as(:owner) { Source.add(kind: "gmail", key: "caixa-da-loja", window: "2d") }
      acting_as(:owner) { Repository.create!(path: Dir.mktmpdir("forno-e-farinha")) }

      [ settings_routine_path, settings_sources_path, settings_repositories_path, settings_doors_path, settings_appearance_path ].each do |path|
        visit path
        assert_selector "main h1"
        assert_no_axe_violations
      end

      [ new_settings_source_entry_path, edit_settings_source_entry_path(source) ].each do |path|
        visit path
        assert_selector "dialog[open]"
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
end

class SettingsWritesBMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
  end

  test "lays out Rotina's line of the day, Fontes and Portas at a phone's width, with axe" do
    [ settings_routine_path, settings_sources_path, settings_doors_path ].each do |path|
      visit path
      assert_selector "main h1"
      assert_no_axe_violations
    end
  end
end
