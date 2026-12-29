require "application_system_test_case"

# Portas and Privacidade in a browser (P6-08): the default folder by the keyboard, and both pages at a phone's width with all there is.
class PortasSystemTest < ApplicationSystemTestCase
  include DiskFixtures, GoalFolderFixtures

  setup { visit dev_session_path }

  test "changes the default folder with the keyboard, after a refusal said beside the field, and gives it back" do
    visit settings_doors_path(porta: "exports")
    find_field("exports[export_folder]").fill_in with: "/nada-demo"
    find("main h1").click
    page.driver.browser.action.send_keys("t").perform
    assert_selector "#exports-folder-refused[role=alert]", text: "não está neste computador agora"
    assert_field "exports[export_folder]", with: "/nada-demo"

    find_field("exports[export_folder]").fill_in with: his("Contadora").to_s
    find("main h1").click
    page.driver.browser.action.send_keys("t").perform
    assert_selector "[data-export-folder]", text: "“Contadora”"
    assert_no_axe_violations
    page.driver.browser.action.send_keys("b").perform
    assert_selector "[data-export-folder]", text: "a pasta de exportações do Brain"
    assert_nil Export::Defaults.current.folder
  end
end

class PortasMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
  end

  test "fits both pages on a phone, with doors on, a memory outside and a folder of a long name" do
    %w[ google focus opportunity_drive ].each { |name| Extension.find_or_initialize_by(name:).update!(version: "1.0.0", kind: "official", enabled: true) }
    acting_as(:owner) { DoorSetting.listed.each(&:turn_on) }
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "openai", "reranker" => "cohere", "decider" => "typesafe" },
      consents: MemorySetup::SLOTS.index_with { "2026-12-14T10:00:00-03:00" })
    Preference.current.tap { it.export_defaults = { "exports" => { "folder" => "/srv/Dropbox/#{"relatorios_da_padaria_" * 6}" } } }.save!

    [ settings_privacy_path, settings_doors_path(porta: "exports"), settings_doors_path(porta: "opportunity_drive") ].each do |path|
      visit path
      assert_selector "main h1"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth"), :<=, 0, path
      # A name of his that wraps has its mark's own padding, 4 px, past its line.
      over = page.evaluate_script("[...document.querySelectorAll('main .card, main .card p, main .card li, main .card dd')].filter(it => !it.closest('.overflow-x-auto') && (it.getBoundingClientRect().right > innerWidth || it.scrollWidth > it.clientWidth + 4)).map(it => it.outerHTML.slice(0, 120))")
      assert_empty over, path
      assert_no_axe_violations
    end
  end
end
