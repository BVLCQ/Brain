require "test_helper"
require_relative "../support/route_pages"

# Atalhos' switch of the keys of one letter (WCAG 2.1.4, P10-02c): off, no page says or binds one, and what a letter pressed is still
# a control that Tab reaches. What the browser does with the keys is letter_keys_system_test's.
class LetterKeysTest < ActionDispatch::IntegrationTest
  LETTER = /(?:\A|\s)\S(?:\s|\z)/
  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] }, "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] }
  }.freeze
  # What the browser's own Tab reaches.
  TABBED = "a[href], button, summary, input, select, textarea"

  setup do
    acting_as(:owner) { %w[ processes opportunities opportunity_drive focus brain2_import ].each { Extension.turn_on(it) } }
    get dev_session_path
  end

  test "turns the letters off and on from Atalhos, says so, and offers Desfazer" do
    get settings_number_keys_path
    assert_select "[data-command=letter-keys][role=switch][aria-checked=true][aria-label='Teclas de uma letra']"
    assert_select "body:not([data-letter-keys])"

    patch settings_letter_keys_path, params: { enabled: "false" }
    assert_redirected_to settings_number_keys_path
    assert_equal "Teclas de uma letra desligadas.", flash[:notice]
    follow_redirect!
    assert_select "[data-command=letter-keys][aria-checked=false]"
    assert_select "body[data-letter-keys=off]"
    assert_select "#toasts", text: /Desfazer/
    assert_select "[data-number-key=pessoas] [data-current-number] kbd", "7", "the numbers are kept"

    patch settings_letter_keys_path, params: { enabled: "false" }
    assert_equal "Nada mudou nas teclas de uma letra.", flash[:notice]
    patch settings_letter_keys_path, params: { enabled: "true" }
    assert_equal "Teclas de uma letra ligadas.", flash[:notice]
    follow_redirect!
    assert_select "[data-command=letter-keys][aria-checked=true]"
    get root_path
    assert_select "nav a[href='/pessoas'][aria-keyshortcuts='7'] [data-nav-number]", "7"
  end

  test "changes through the JSON face, relayed, refuses an agent alone and a value that is none, and settings.show tells it" do
    as_token("escrita", :patch, "/configuracoes/atalhos/letras/chave.json", { enabled: false })
    assert_refused "gate_required"
    as_token("relay", :patch, "/configuracoes/atalhos/letras/chave.json", { enabled: "talvez", quote: "ok" })
    assert_refused "usage"
    as_token("relay", :patch, "/configuracoes/atalhos/letras/chave.json", { quote: "ok" })
    assert_refused "usage"
    assert Preference.current.letter_keys?

    as_token("relay", :patch, "/configuracoes/atalhos/letras/chave.json", { enabled: false, quote: "desliga as letras" })
    assert_response :success
    assert_equal({ "letter_keys" => false }, response.parsed_body["data"])
    as_token("relay", :get, "/configuracoes.json", {})
    assert_equal false, response.parsed_body.dig("data", "preferences", "letter_keys")
  end

  test "leaves no letter said or bound on any page, and each control that had one where Tab reaches it" do
    pages = RoutePages.all
    keyed = pages.sum do |path|
      get path
      assert_select "body:not([data-letter-keys])", { count: 1 }, path # an extension that is off has a page too, and it is no 200
      letters = css_select("[aria-keyshortcuts], [data-row-key]").select { "#{it["aria-keyshortcuts"]} #{it["data-row-key"]}".match?(LETTER) }
      stray = letters.reject { it.matches?(TABBED) && it["tabindex"] != "-1" }
      assert_empty stray.map { it.to_s.first(200) }, "#{path}: only a key reaches it"
      letters.size
    end
    assert_operator keyed, :>, pages.size * 8, "the pages have letters to lose"

    acting_as(:owner) { Preference.current.set_letter_keys(false) }
    pages.each do |path|
      get path
      assert_select "body[data-letter-keys=off]", { count: 1 }, path
      css_select("[aria-keyshortcuts], [data-row-key]").each { assert_no_match LETTER, "#{it["aria-keyshortcuts"]} #{it["data-row-key"]}", path }
      css_select("[data-action*='hotkey#']").each { |control| assert_empty control["data-action"].scan(/keydown\.(?:shift\+)?(?:\w|question|backtick|bracket\w+)@/), path }
      assert_empty css_select("[data-nav-number]").map(&:text), path
    end
  end

  test "gives a gate's Aceitar the key that every dialog takes, and a question's answers no letter" do
    acting_as(:owner) { Preference.current.set_letter_keys(false) }
    post settings_door_switch_path("backup")
    assert_select "dialog#gate-dialog[data-gate=confirm] [data-command=gate-submit]" do |(accept)|
      assert_equal "Meta+Enter Control+Enter", accept["aria-keyshortcuts"]
      assert_equal "⌘↵", accept.at_css("kbd").text
    end

    get question_path("ASK-0901")
    assert_select "[data-option] span[aria-hidden=true]", text: /\S/, count: 0
    acting_as(:owner) { Preference.current.set_letter_keys(true) }
    get question_path("ASK-0901")
    assert_select "[data-option] span[aria-hidden=true]", text: "A", count: 1
  end

  test "says on Aparência and on Visão geral that they are off" do
    acting_as(:owner) { Preference.current.set_letter_keys(false) }

    get settings_appearance_path(aba: "teclas")
    assert_select "[data-letter-keys-off]", text: /desligadas em Atalhos/
    get settings_path
    assert_match "teclas de uma letra desligadas", response.body
    acting_as(:owner) { Preference.current.set_letter_keys(true) }
    get settings_appearance_path(aba: "teclas")
    assert_select "[data-letter-keys-off]", count: 0
  end

  private
    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
        verb == :get ? get(path, headers:) : process(verb, path, params: body.to_json, headers:)
      end
    end

    def assert_refused(code)
      assert_equal code, response.parsed_body.dig("error", "code"), response.body
    end
end
