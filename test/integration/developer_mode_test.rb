require "test_helper"

# Modo desenvolvedor over requests (N-06, spec/11 §8; the owner's pick D of `ext-dev`): its switch, which lives here only,
# the native extensions the folder holds with their switches, problems and errors, and "garantias suspensas" on
# Privacidade, Saúde, Extensões and here while a native extension's code runs.
class DeveloperModeTest < ActionDispatch::IntegrationTest
  include NativeFixtures

  setup do
    get dev_session_path
    %w[ forno_painel forno_quebrado ].each { place_native(it) }
  end

  teardown { Brain::NativeExtensions.instance_variable_set(:@required, []) }

  test "shows the switch first, the native extensions under it, and the folder and the updates folded away" do
    get settings_developer_mode_path

    assert_response :success
    assert_select "h1", text: "Modo desenvolvedor"
    assert_select "[data-developer-mode=off] h2", text: "Modo desenvolvedor desligado"
    assert_select "[data-developer-mode=off] form[action=?] button[aria-keyshortcuts=m]", settings_developer_mode_path, text: "Ligar o modo desenvolvedor"
    assert_select "[data-developer-mode] input[name=typed]", count: 0
    assert_select "li[data-native=forno_painel][data-state=off] button[role=switch][disabled]"
    assert_select "#natives", text: /Ligue o modo desenvolvedor para ligar uma nativa/
    assert_select "details[data-natives-folder] summary", text: "Pasta"
    assert_select "details[data-natives-updates] li", count: 5
    assert_select "[data-guarantees-suspended]", count: 0
    assert_no_broken_text
  end

  test "turns developer mode on through its typed consent gate, then a native extension on after its check, and off" do
    post settings_developer_mode_path, headers: { "Referer" => settings_developer_mode_url }
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=typed_consent] input[name='gate[typed]']"
    post settings_developer_mode_path, params: { gate: { ticket: css_select("input[name='gate[ticket]']").first["value"], typed: "ok" } }
    assert_redirected_to settings_developer_mode_path
    follow_redirect!
    assert_select "[data-developer-mode=on] button[aria-keyshortcuts=m]", text: "Desligar o modo desenvolvedor"
    assert_select "li[data-native=forno_painel] form[action=?] button[role=switch][aria-checked=false]", settings_native_extensions_path

    post settings_native_extensions_path, params: { name: "forno_painel" }
    assert_redirected_to settings_developer_mode_path(anchor: "natives")
    follow_redirect!
    assert_select "#toasts", text: /forno_painel passou na checagem e foi ligada. O Brain reinicia para carregá-la/
    assert_select "li[data-native=forno_painel][data-state=on]", text: /carrega quando o Brain reiniciar/
    assert_equal 1, @restarts

    delete settings_native_extension_path("forno_painel")
    follow_redirect!
    assert_select "li[data-native=forno_painel][data-state=off]"
  end

  test "keeps a failing one off with its error, Tentar de novo and the request for the agent; a refused folder has no switch" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
    fail_check("forno_quebrado", "load_failed", "ArgumentError: o forno não acende")
    File.symlink(native_root.join("forno_painel/extension.yml"), native_root.join("forno_painel/again.yml"))

    post settings_native_extensions_path, params: { name: "forno_quebrado" }
    follow_redirect!

    assert_select "#toasts .alert-error", text: /não passou na checagem e ficou desligada. Não carregou/
    assert_select "li[data-native=forno_quebrado]" do
      assert_select "[data-native-error]", text: "“Não carregou. Erro: ArgumentError: o forno não acende”"
      assert_select "form[action=?] button[data-command=native-retry]", settings_native_extensions_path, text: "Tentar de novo"
      assert_select "details[data-ask-agent] textarea[readonly]", text: /A extensão nativa forno_quebrado.*o forno não acende/
    end
    assert_select "li[data-native=forno_painel] button[role=switch][disabled]"
    assert_select "li[data-native=forno_painel] [data-native-problem]", text: /atalho para fora dela/
  end

  test "answers JSON: developer mode and the native extensions the folder holds" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }

    get settings_developer_mode_path(format: :json)
    assert_equal [ true, %w[ forno_painel forno_quebrado ] ], [ response.parsed_body.dig("data", "developer_mode"), response.parsed_body.dig("data", "natives").pluck("name") ]
  end

  test "says the guarantees are suspended on Privacidade, Saúde, Extensões and here while a native extension's code runs" do
    acting_as(:owner) do
      Preference.current.turn_on_developer_mode(typed: "ok")
      Extension::Natives.turn_on("forno_painel")
    end
    Brain::NativeExtensions.required << "forno_painel"

    [ settings_privacy_path, settings_extensions_path, settings_developer_mode_path ].each do |path|
      get path
      assert_select "[data-guarantees-suspended]", { text: /Garantias suspensas: a extensão nativa forno_painel tem acesso total ao Brain/ }, path
    end
    get settings_health_path
    assert_select "[data-check=natives]", text: /Garantias suspensas: a extensão nativa forno_painel tem acesso total/
  end

  test "shows on Saúde a native extension that failed, with Tentar de novo and the request for the agent" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
    Extension.create!(name: "forno_quebrado", kind: "native_local", version: "1.0.0", last_error: "Não carregou. Erro: ArgumentError: o forno não acende")

    get settings_health_path

    assert_select "[data-check='native.forno_quebrado']" do
      assert_select "h2", text: "Extensão nativa forno_quebrado"
      assert_select ".badge-outline", { count: 0 }, "no extension-check tag: the Core reports it"
      assert_select "p", text: /ficou desligada, com o estado e os dados guardados. Não carregou/
      assert_select "form[action=?] button[data-command=native-retry]", settings_native_extensions_path
      assert_select "details[data-ask-agent]"
      assert_select "a[href=?]", settings_developer_mode_path
    end
  end

  test "names on Atualização a native extension the new release could not load, and lists no native card on Extensões" do
    Update.job.start({ "version" => "3.0.1", "from" => "3.0.0" })
    Update.job.update { it["native"] = { "precheck" => { "forno_quebrado" => { "ok" => false, "reason" => "load_failed" }, "forno_painel" => { "ok" => true } } } }
    Update.job.finish(:succeeded)

    get settings_update_path
    assert_select "[data-native-precheck]", text: /Na versão 3.0.1, a extensão nativa forno_quebrado não carregou/

    Extension.create!(name: "forno_painel", kind: "native_local", version: "1.0.0")
    get settings_extensions_path
    assert_select "article[data-extension=forno_painel]", count: 0
  end

  test "takes no provenance from the owner's page" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }

    delete settings_developer_mode_path, params: { prov: "observado", source: "SRC-0001" }
    assert_redirected_to settings_developer_mode_path
    assert_equal [ "owner", *Eventable::DEFAULT_PROVENANCE["owner"] ],
      Event.where(action: "preference_developer_mode_disabled").sole.then { [ it.presence, it.prov, it.source ] }
  end

  test "is turned off by an agent alone that says where its fact comes from, and by none that does not" do
    acting_as(:owner) { Preference.current.turn_on_developer_mode(typed: "ok") }
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token
    off = ->(**params) { delete settings_developer_mode_path(format: :json), params:, as: :json, headers: { "Authorization" => "Bearer #{token}" } }

    off.call
    assert_equal [ "validation", "prov" ], response.parsed_body["error"].values_at("code", "field")
    assert Preference.current.reload.developer_mode

    off.call(prov: "observado", source: "SRC-0001")
    assert_response :success
    assert_not Preference.current.reload.developer_mode
    assert_equal [ [ "preference_developer_mode_enabled", "owner", *Eventable::DEFAULT_PROVENANCE["owner"] ], [ "preference_developer_mode_disabled", "agent", "observado", "SRC-0001" ] ],
      Event.where("action LIKE 'preference_developer_mode_%'").order(:id).pluck(:action, :presence, :prov, :source)
  end
end
