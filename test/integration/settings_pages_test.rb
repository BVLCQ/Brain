require "test_helper"

# Configurações (spec/04 §4, P2-11), read-only: every section renders in the shell with its own menu, and a secret is
# only ever "definida" or "ausente" (B-12, M-05).
class SettingsPagesTest < ActionDispatch::IntegrationTest
  SECRET = "demo-secret-value-0001-do-not-show" # secret-scan: allow

  test "asks for the owner's session before showing any section" do
    Nav::SETTINGS.each do |setting|
      get setting.path

      assert_response :unauthorized
      assert_select "nav[aria-label=?]", "Seções de Configurações", count: 0
    end
  end

  test "renders every section with one h1, the sections in the sidebar in the place of the areas, and its own marked" do
    sign_in_as_owner

    Nav::SETTINGS.each do |setting|
      get setting.path

      assert_response :success, setting.path
      assert_select "h1", count: 1
      assert_select "nav[aria-label=?]", "Seções de Configurações", count: 1
      assert_select "aside#shell-sidebar nav", count: 1
      assert_select "aside#shell-sidebar nav[aria-label=?]", "Seções de Configurações", count: 1 do
        assert_equal Nav::SETTINGS.map { [ it.path, I18n.t(it.label) ] }, css_select("#settings-menu nav ul.menu a").map { [ it["href"], it.text.strip ] }
        assert_select "ul.menu a[aria-current=page]", count: 1, text: I18n.t(setting.label)
      end
      assert_no_broken_text(response.body, setting.path)
    end
  end

  test "Visão geral puts what asks for attention first, each with its way in" do
    sign_in_as_owner
    get settings_path

    assert_select "h1", text: "Configurações"
    assert_select "[data-settings-attention] li[data-setting=profile] a[href=?]", settings_profile_path, text: "Abrir"
    assert_select "[data-settings-attention] li[data-setting=sources]"
    assert_select "[data-settings-in-order] li[data-setting=agents]", text: /Claude Code/
    assert_select "[data-settings-in-order] li[data-setting=profile]", count: 0
  end

  test "Saúde lists the checks from the model, each with its level and cause" do
    sign_in_as_owner
    get settings_health_path

    assert_select "[data-check]", count: Health::Checks.all.size
    assert_select "[data-health-in-order] li[data-check=originals]", text: /Todos os originais estão na pasta/
    assert_select "[data-health-in-order] li[data-check=originals] .sr-only", text: "em ordem"
  end

  test "Memória says a key is definida or ausente and never shows its value" do
    Credential.create!(key: MemorySetup.credential_key("embeddings"), value: SECRET)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "openai" })
    sign_in_as_owner

    get settings_memory_path

    assert_select "tr[data-slot=embeddings] [data-secret=set]", text: "definida"
    assert_select "tr[data-slot=llm] [data-secret=missing]", text: "ausente"
    assert_select "tr[data-slot=reranker] [data-secret]", count: 0
    assert_select "[data-secret]" do |badges|
      assert badges.all? { it.text.strip.in?(%w[ definida ausente ]) }
    end
    assert_not_includes response.body, SECRET
    assert_select "#memory-egress ~ ul li", minimum: 1
  end

  test "no section shows a stored secret's value" do
    MemorySetup::Catalog.slots.each { Credential.create!(key: MemorySetup.credential_key(it), value: "#{SECRET}-#{it}") }
    sign_in_as_owner

    Nav::SETTINGS.each do |setting|
      get setting.path

      assert_not_includes response.body, SECRET, setting.path
    end
  end

  test "Perfil shows the owner's profile, and the areas in their own tab" do
    Profile.create!(name: "Você (demo)", role: "sócio-padeiro", email: "voce-demo@example.com", about: "Padeiro.\nSócio.")
    sign_in_as_owner

    get settings_profile_path
    assert_select "[data-profile-tab=voce] dd", text: "Você (demo)"
    assert_select "a.tab-active[href=?]", settings_profile_path, text: "Você"
    assert_select "[data-area]", count: 0

    get settings_profile_path(aba: "areas")
    assert_select "a.tab-active", text: "Áreas (#{Area.count})"
    assert_select "[data-area]", count: Area.count
    assert_select "[data-area=producao] .badge", text: "cozinha"
  end

  test "Perfil teaches the next step while it is empty" do
    sign_in_as_owner
    get settings_profile_path(aba: "nada")

    assert_select "[data-profile-tab=voce] p", text: /Perfil vazio/
  end

  test "Portas lists the Core's doors and those of the extensions that are on, each off until turned on" do
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    sign_in_as_owner
    get settings_doors_path

    assert_select "li[data-door]", count: 1
    assert_select "li[data-door=feedback]", count: 0
    assert_select "li[data-door=backup] a", text: /\bligada/
    assert_select "li[data-door=exports], nav:first-of-type [data-exports-entry]", count: 0
    assert_select "li[data-door=focus]", count: 0

    acting_as(:owner) { extensions(:focus).turn_on }
    get settings_doors_path
    assert_select "li[data-door=focus] a", text: /Foco na agenda.*desligada/m
  end

  test "Privacidade lists the egress register without content" do
    EgressEntry.create!(purpose: "update.check", host: "example.com", classification: "remote", allowed: true, bytes_out: 0,
      payload_class: "none")
    sign_in_as_owner
    get settings_privacy_path

    assert_select "[data-privacy-summary]", text: /1 envio do Brain para fora/
    assert_select "tr[data-egress=remote]", text: /procurar atualização.*example\.com/m
  end

  test "Privacidade says a purpose Brain no longer has in words, never its key" do
    EgressEntry.new(purpose: "door.github", host: "api.github.com", classification: "remote", allowed: false, bytes_out: 0, payload_class: "none").save!(validate: false)
    sign_in_as_owner
    get settings_privacy_path

    assert_select "tr[data-egress=remote]", text: /um motivo que o Brain não tem mais.*api\.github\.com/m
    assert_no_match(/door\.github/, response.body)
  end

  test "Privacidade words a door run's row: the connector carried it, never a host of Brain's own" do
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    harness = Harness.first
    acting_as(:owner) do
      approval = Approval.grant(DoorSetting.find_by!(door: "docs"), via: "ui", payload: "conteúdo aprovado")
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("conteúdo aprovado"),
        harness:, tools: DoorSetting.find_by!(door: "docs").tools, approval:, bytes_out: 421)
    end
    sign_in_as_owner
    get settings_privacy_path

    assert_select "tr[data-egress-door=docs]", text: /porta do Google Docs/
    assert_select "tr[data-egress-door=docs] span", text: /pelo conector do agente/
    assert_select "tr[data-egress-door=docs]", text: /fora da máquina/
    assert_not_includes response.body, "conteúdo aprovado"
  end

  test "Portas shows a door whose consent the declaration left behind, and offers to authorize it again" do
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: nil)
    sign_in_as_owner
    get settings_doors_path(porta: "docs")

    assert_select "[data-door-detail=docs] p[data-door-consent=missing]", text: /não tem o seu consentimento registrado/
    assert_select "[data-door-detail=docs] button[data-command=door-on][aria-keyshortcuts=l]", text: "Autorizar de novo"
    assert_select "[data-door-detail=docs] button[data-command=door-off]", { count: 1 }, "he may refuse the declaration instead"
    assert_select "[data-door-detail=docs] p[data-door-consent=changed]", count: 0
    assert_select "[data-door-detail=docs] .badge-warning", text: "espera a sua autorização"
    assert_select "li[data-door=docs] .status-warning", { count: 1 }, "a door that cannot run is never shown as working"

    # Changed, not missing: the other void, in its own words, the same control.
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: "stale" * 8)
    get settings_doors_path(porta: "docs")
    assert_select "[data-door-detail=docs] p[data-door-consent=changed]", text: /mudou depois do seu consentimento/
    assert_select "[data-door-detail=docs] button[data-command=door-on]", text: "Autorizar de novo"
  end

  test "Portas words a door off, consented, in the words of a first turning on, and never the void ones" do
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    sign_in_as_owner
    get settings_doors_path(porta: "docs")

    assert_select "[data-door-detail=docs] p[data-door-consent]", count: 0
    assert_select "[data-door-detail=docs] button[data-command=door-off][aria-keyshortcuts=d]", text: "Desligar a porta"
    assert_select "[data-door-detail=docs] button[data-command=door-on]", count: 0

    # Off, with a stale stamp: closed, not void — the words of a first turning on, for Ligar consents again anyway.
    acting_as(:owner) { DoorSetting.find_by!(door: "docs").turn_off }
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: "stale" * 8)
    get settings_doors_path(porta: "docs")
    assert_select "[data-door-detail=docs] p[data-door-consent]", { count: 0 }, "off: closed, not void; the words of a first turning on"
    assert_select "[data-door-detail=docs] button[data-command=door-on]", text: "Ligar a porta"
  end

  test "Repositórios and Instância keep paths off the screen" do
    Repository.create!(path: "/srv/forno-demo/site")
    sign_in_as_owner

    get settings_repositories_path
    assert_select "[data-repository]", text: /site/
    assert_not_includes response.body, "/srv/forno-demo"

    get settings_instance_path
    assert_select "dd[data-version]", text: "Brain #{Brain::Constants::VERSION}"
    assert_select "[data-danger-zone] h2", text: "Zona de perigo"
    assert_not_includes response.body, Rails.root.to_s
  end

  test "Aparência opens on Tema and switches to Teclas and App by its tabs" do
    sign_in_as_owner

    get settings_appearance_path
    assert_select "[data-appearance-tab=tema] [data-theme-card]", count: 3

    get settings_appearance_path(aba: "teclas")
    assert_select "[data-keyboard] kbd", count: 10
    assert_select "tr[data-page]", count: Nav.entries.size
    assert_select "tr[data-page=inicio] kbd", text: "1"

    get settings_appearance_path(aba: "app")
    assert_select "[data-appearance-tab=app]"
  end

  test "the version at the foot of the sidebar opens Novidades" do
    sign_in_as_owner
    get Nav::NEWS_PATH

    assert_select "h1", text: "Novidades"
    assert_select "h2", text: "Versão #{Brain::Constants::VERSION}"
    assert_select "ul.menu a[aria-current=page]", count: 1, text: "Atualização e Novidades"
    assert_select "ul.menu a", text: /Novidades/, count: 1
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
