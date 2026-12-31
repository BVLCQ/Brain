require "application_system_test_case"

# Configurações in a real browser (spec/04 §4, P2-11), read-only: reached from the sidebar, each section in its own
# menu, the owner's picks (Visão geral C, Perfil B, Aparência C, Instância D), and secrets only as "definida" or
# "ausente" (B-12, M-05).
class ConfigurationsTest < ApplicationSystemTestCase
  SECRET = "demo-secret-value-0002-do-not-show" # secret-scan: allow

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "opens Visão geral from the sidebar, with what asks for attention first" do
    within("aside") { click_link "Configurações" }

    assert_selector "h1", text: "Configurações"
    assert_current_path "/configuracoes"
    within "aside nav[aria-label='Seções de Configurações']" do
      assert_selector "ul.menu a", count: Nav::SETTINGS.size
      assert_selector "ul.menu a[aria-current=page]", text: "Visão geral"
    end

    attention = find("[data-settings-attention]")
    in_order = find("[data-settings-in-order]")
    assert attention.rect.y < in_order.rect.y, "what asks for attention comes before what is in order"
    within(attention) { assert_selector "li[data-setting=profile]", text: "Perfil" }

    within(attention) { find("li[data-setting=profile]").click_link("Abrir") }
    assert_selector "h1", text: "Perfil"
  end

  test "walks every section from the menu" do
    visit settings_path

    Nav::SETTINGS.drop(1).each do |setting|
      within("aside nav[aria-label='Seções de Configurações'] ul.menu") { click_link I18n.t(setting.label) }

      assert_current_path setting.path
      assert_selector "h1", count: 1
      assert_selector "aside nav[aria-label='Seções de Configurações'] ul.menu a[aria-current=page]", text: I18n.t(setting.label), count: 1
    end
  end

  test "says a memory key is definida or ausente and never shows its value" do
    Credential.create!(key: MemorySetup.credential_key("llm"), value: SECRET)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic" })

    visit settings_memory_path

    within("tr[data-slot=llm]") { assert_text "definida" }
    within("tr[data-slot=embeddings]") { assert_text "não usa chave" }
    all("[data-secret]", minimum: 1).each { assert_includes %w[ definida ausente ], it.text }
    assert_not_includes page.html, SECRET
  end

  test "switches Perfil between Você and Áreas with its tabs" do
    Profile.create!(name: "Você (demo)", role: "sócio-padeiro")
    visit settings_profile_path

    assert_selector "[data-profile-tab=voce] dd", text: "Você (demo)"

    click_link "Áreas (#{Area.count})"

    assert_selector "[data-profile-tab=areas] [data-area]", count: Area.count
    assert_selector "[data-area=producao]", text: "Produção"
  end

  test "switches Aparência between Tema, Teclas and App with its tabs" do
    visit settings_appearance_path
    assert_selector "[data-theme-card]", count: 3

    click_link "Teclas"
    assert_selector "[data-keyboard] kbd", count: 10
    within("tr[data-page=pessoas]") { assert_selector "kbd", text: "7" }

    click_link "App"
    assert_selector "[data-appearance-tab=app]"
  end

  test "keeps Instância's danger zone below this installation" do
    visit settings_instance_path

    this = find("#instance-this")
    danger = find("[data-danger-zone]")
    assert this.rect.y < danger.rect.y
    assert_text "Brain #{Brain::Constants::VERSION}"
  end

  %w[light dark].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Visão geral and Memória in the #{scheme} theme" do
      emulate_color_scheme(scheme)

      [ settings_path, settings_memory_path, settings_appearance_path ].each do |path|
        visit path
        assert_selector "h1"
        assert_no_axe_violations
      end
    end
  end
end

# Configurações at a phone's width (E-21): its menu is in the drawer, as the areas are elsewhere.
class ConfigurationsMobileTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "shows the sections in the drawer, and nothing of them on the page" do
    visit settings_path
    assert_no_selector "nav[aria-label='Seções de Configurações']", visible: true
    assert_no_selector "main nav", visible: :all

    click_button "Abrir o menu"
    within "aside nav[aria-label='Seções de Configurações']" do
      assert_selector "ul.menu a[aria-current=page]", text: "Visão geral", visible: true
      click_link "Memória"
    end

    assert_selector "h1", text: "Memória"
    assert_no_axe_violations
  end

  test "Visão geral stays as wide as the phone with a word that has no break" do
    Profile.create!(name: "Pão" + "o" * 90, role: "sócio-padeiro")
    visit settings_path

    assert_selector "[data-setting=profile]", text: "Pãooo"
    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390
  end
end
