require "application_system_test_case"

# Configurações writes in a real browser (P3-13): an area added in Perfil › Áreas with the portfolio extensions off
# (O-01), a page's number key changed in Atalhos and then used (O-09), the profile's proposed change applied by its key
# (C-10), and every new form and page in both themes with axe.
class SettingsWritesSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio-padeiro") }
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "adds an area in Perfil › Áreas with the portfolio extensions off, by the keyboard" do
    assert %w[ processes opportunities ].none? { Brain::Extensions.on?(it) }
    assert_no_selector "nav a[href='/portfolio']"

    visit settings_profile_path(aba: "areas")
    focus_page
    press "n"

    assert_selector "dialog[open] h2", text: "Nova área"
    fill_in "Nome", with: "Pós-venda"
    fill_in "Também chamada de", with: "encomendas, retirada"
    press [ :control, :enter ]

    assert_selector "#toasts", text: "Área Pós-venda adicionada."
    assert_selector "[data-area=pos-venda]", text: /Pós-venda.*encomendas.*retirada/m
    assert_equal %w[ encomendas retirada ], Area.find_by!(slug: "pos-venda").aliases
  end

  test "changes a page's number key in Atalhos, and the new key opens it" do
    visit settings_number_keys_path
    within("[data-number-key=decisoes]") do
      select "8", from: "Tecla de Decisões"
      click_button "Salvar"
    end

    assert_selector "#toasts", text: "Decisões abre com 8."
    assert_selector "[data-number-key=decisoes] [data-current-number] kbd", text: "8"
    assert_selector "nav a[href='/decisoes'][aria-keyshortcuts='8']"

    visit "/atividade"
    focus_page
    press "8"
    assert_selector "h1", text: "Decisões"
    assert_current_path "/decisoes"

    visit settings_number_keys_path
    within("[data-number-key=pessoas]") do
      select "sem tecla", from: "Tecla de Pessoas"
      click_button "Salvar"
    end
    assert_selector "#toasts", text: "Pessoas ficou sem tecla."
    # The save streams its refresh of the page (#45): the header's node is one the morph replaces —
    # settle before focusing the page to press its key (#40).
    assert_page_settled
    focus_page
    press "7"
    assert_current_path settings_number_keys_path
  end

  test "applies the change an agent proposed to the profile with a" do
    acting_as(:agent) { Profile.sole.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }

    visit settings_profile_path
    assert_selector "[data-profile-proposal] [data-proposed=role]", text: /sócio-padeiro\s*→\s*sócio e chef/
    focus_page
    until_answered { press "a" }

    assert_selector "#toasts", text: "Proposta aplicada ao perfil."
    assert_selector "[data-profile-field=role]", text: "sócio e chef"
    assert_no_selector "[data-profile-proposal]"
  end

  test "never fills a pasted key back into Memória's field" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-antes" } }) }

    visit settings_memory_path
    within("form[data-memory-key=llm]") do
      fill_in "Nova chave do modelo de IA", with: "chave-demo-nunca-na-tela"
      click_button "Trocar"
    end

    assert_selector "#toasts", text: "Chave do modelo de IA definida."
    assert_selector "tr[data-slot=llm] [data-secret=set]", text: "definida"
    assert_equal "", find("form[data-memory-key=llm] input[type=password]").value
    assert_no_text "chave-demo-nunca-na-tela"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Perfil, its forms, Áreas, Atalhos and Memória's key field, in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      acting_as(:agent) { Profile.sole.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }
      acting_as(:owner) { Preference.current.set_number_key("decisoes", "8") }

      [ settings_profile_path, settings_profile_path(aba: "areas"), settings_number_keys_path, settings_memory_path ].each do |path|
        visit path
        assert_selector "main h1"
        assert_no_axe_violations
      end

      [ edit_settings_profile_path, new_settings_profile_area_path, edit_settings_profile_area_path("producao") ].each do |path|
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

    # A key, or a chord given as an array (the control key held down while the other goes).
    def press(*keys)
      if keys.first.is_a?(Array)
        modifier, *rest = keys.first
        page.driver.browser.action.key_down(modifier).send_keys(*rest).key_up(modifier).perform
      else
        page.driver.browser.action.send_keys(*keys).perform
      end
    end
end

# The same pages at a phone's width: Atalhos' lines wrap, and the forms still open over the page.
class SettingsWritesMobileSystemTest < MobileSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
  end

  test "lists Atalhos and opens Nova área at a phone's width, with axe" do
    visit settings_number_keys_path
    assert_selector "[data-number-key=pessoas] select"
    assert_no_axe_violations

    visit new_settings_profile_area_path
    assert_selector "dialog[open] h2", text: "Nova área"
    assert_no_axe_violations
  end
end
