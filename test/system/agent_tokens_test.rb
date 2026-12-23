require "application_system_test_case"

# Configurações › Agentes' tokens in a real browser (spec/03 §3, P4-01): the owner names a token and ticks its scopes,
# sees it once, masked, with a button that copies it; a reload shows it no more; Revogar asks first, and the agent's next
# request is refused. The Autorizar page a terminal opens shows its code and the owner's switches.
class AgentTokensSystemTest < ApplicationSystemTestCase
  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "creates a token, shows it once, masked, and revokes it after asking" do
    visit settings_agents_path
    fill_in "Nome do agente", with: "Codex no notebook"
    assert_checked_field "Retransmitir o que você aprova"
    assert_no_checked_field "Escrita"
    click_button "Criar token"

    # The create streams its refresh of the page (#45): the panel's nodes are ones the morph replaces,
    # and the token is read off one of them — settle before reaching into it (#40).
    assert_page_settled
    within("[data-issued-token='Codex no notebook']") do
      field = find("input[type=password]", visible: true)
      assert_equal AccessToken.sole, AccessToken.authenticate(field.value)
      assert_selector "button", text: "Copiar"
    end
    assert_selector "tr[data-access-token='Codex no notebook'] [data-scope]", count: 2
    assert_field "Nome do agente", with: ""
    assert_no_axe_violations

    # Back from another page: Turbo restores its snapshot of Agentes, which never kept the token.
    click_on "Início", match: :first
    assert_selector "h1", text: "Início"
    page.go_back
    assert_selector "tr[data-access-token='Codex no notebook']"
    assert_no_selector "[data-issued-token]"
    assert_no_selector "input[type=password]", visible: :all

    visit settings_agents_path
    assert_no_selector "[data-issued-token]"

    accept_confirm(/Revogar o token “Codex no notebook”\?/) do
      within("tr[data-access-token='Codex no notebook']") { click_button "Revogar" }
    end
    assert_text "Token “Codex no notebook” revogado"
    assert_no_selector "tr[data-access-token]"
    assert_predicate AccessToken.sole, :revoked?
  end

  test "shows a terminal's request with its code, relaying on and writing off by default" do
    digest = Digest::SHA256.hexdigest("token-do-terminal")
    visit new_settings_agents_authorization_path(digest:, state: "s" * 43, callback_port: 49152, name: "Codex")

    assert_selector "h2", text: "“Codex” pede um token"
    assert_selector "[data-match-code]", text: digest.first(8).upcase.insert(4, "-")
    assert_checked_field "Retransmitir o que você aprova"
    assert_no_checked_field "Escrita"
    assert_button "Autorizar"
    assert_link "Recusar", href: "http://127.0.0.1:49152/callback?state=#{"s" * 43}&error=recusado"
  end

  %w[ light dark ].each do |scheme|
    test "passes axe-core WCAG 2.2 AA on Agentes and Autorizar in the #{scheme} theme" do
      emulate_color_scheme(scheme)
      acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read relay ]) }

      [ settings_agents_path, new_settings_agents_authorization_path(digest: "ab" * 32, state: "s" * 43, callback_port: 49152) ].each do |path|
        visit path
        assert_selector "h1"
        assert_no_axe_violations
      end
    end
  end
end
