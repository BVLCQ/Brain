require "test_helper"
require "support/package_fixtures"

# Rede de uma extensão, over Configurações › Extensões (P7-03b, R4, R8): he reads the hosts, types his yes, pastes the key, and
# takes both back; and nothing shows the key again.
class ExtensionNetworkTest < ActionDispatch::IntegrationTest
  include PackageFixtures, NativeFixtures, GateLines

  KEY = "chave-demo-pedidos-0001" # secret-scan: allow
  API, PHOTOS = PackageFixtures::HOSTS

  setup do
    @before = loaded_now
    write_connected
    read_packages
    get dev_session_path
  end

  teardown { put_back(@before) }

  test "turns on from the dialog that lists the hosts, and the card says his yes is missing" do
    get settings_extensions_path
    assert_select "article[data-extension=pedidos_demo]" do
      assert_select "a[role=switch][href=?]", new_settings_extension_activation_path("pedidos_demo")
      assert_select "[data-extension-network]", count: 0
    end
    get new_settings_extension_activation_path("pedidos_demo")
    assert_select "[data-extension-permissions] li", text: /#{Regexp.escape(API)}.*#{Regexp.escape(PHOTOS)}/
    assert_no_match(/extension\.pedidos_demo/, response.body)

    turn_on_package
    get settings_extensions_path
    assert_select "article[data-extension=pedidos_demo] [data-extension-network=asked]", text: /ainda sem o seu sim/
    assert_select "article[data-extension=pedidos_demo] a[href=?]", settings_extension_network_path("pedidos_demo"), text: "Ver a rede"
    assert_select "article[data-extension=processes] [data-extension-network]", count: 0
  end

  test "opens on his typed yes to the hosts he read, and closes on one press" do
    turn_on_package
    get settings_extension_network_path("pedidos_demo")
    assert_select "dialog#extension-network" do
      assert_select "[data-extension-network=asked]", text: /Nada sai até você permitir/
      assert_select ".translation_missing", count: 0
      assert_select "h2", text: "Rede de “Demo pedidos_demo”"
      assert_select "h2 .b-theirs", { text: "“Demo pedidos_demo”" }, "a package's own words, told from Brain's"
      HOSTS.each { |host| assert_select "li", text: host }
      assert_select "[data-extension-key=missing]"
      assert_select "input[type=password]", count: 0
    end

    post settings_extension_network_path("pedidos_demo")
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=typed_consent] [data-gate-act]", text: "Permitir que esta extensão se conecte à internet"
    lines = gate_lines_shown.join("\n")
    [ "Demo pedidos_demo", API, PHOTOS, "Pode usar uma chave que você colar, só em" ].each { assert_includes lines, it }
    ticket = ticket_shown

    post settings_extension_network_path("pedidos_demo"), params: { gate: { ticket:, typed: "talvez" } }
    assert_response :unprocessable_content
    assert_equal "asked", extension.network_state

    # The hosts changed while the dialog was open: the ticket is of those he read.
    write_connected(hosts: [ *HOSTS, "loja.forno-demo.example" ])
    read_packages
    post settings_extension_network_path("pedidos_demo"), params: { gate: { ticket: ticket_shown, typed: "ok" } }
    assert_response :unprocessable_content
    assert_equal "asked", extension.network_state
    assert_includes gate_lines_shown.join, "loja.forno-demo.example"

    post settings_extension_network_path("pedidos_demo"), params: { gate: { ticket: ticket_shown, typed: "ok" } }
    assert_redirected_to settings_extension_network_path("pedidos_demo")
    assert_equal [ "allowed", "extensions.network" ], [ extension.network_state, Approval.last.command ]
    get settings_extensions_path
    assert_select "article[data-extension=pedidos_demo] [data-extension-network=allowed]", text: /permitida/

    write_connected
    read_packages
    get settings_extension_network_path("pedidos_demo")
    assert_select "dialog [data-extension-network=changed]", text: /A lista mudou/

    allow
    delete settings_extension_network_path("pedidos_demo")
    follow_redirect!
    assert_select "#toasts", text: /Rede de Demo pedidos_demo fechada/
    assert_equal "asked", extension.network_state
  end

  test "keeps the key he pastes, and no page, answer or log says it, kept or refused" do
    turn_on_package
    allow
    pages = []
    log = logging do
      patch settings_extension_credential_path("pedidos_demo"), params: { credential: { secret: "#{KEY} duas" } }
      pages << response.body << flash.to_h.to_json
      assert_equal 0, Credential.count
      patch settings_extension_credential_path("pedidos_demo"), params: { credential: { secret: KEY } }
      pages << response.body << flash.to_h.to_json
      # One that is not in its field is refused, and the log keeps neither its name nor where it was.
      [ { credential: KEY }, { credential: [ KEY ] }, { credential: { secret: [ KEY ] } }, { credential: { outro: KEY } }, { credential: { secret: { KEY => "1" } } } ].each do |params|
        patch settings_extension_credential_path("pedidos_demo"), params: params
        assert_response :bad_request
        pages << response.body
      end
      patch "#{settings_extension_credential_path("pedidos_demo")}?credential=#{KEY}"
      assert_response :bad_request
      pages << response.body
      [ settings_extension_network_path("pedidos_demo"), settings_extensions_path, settings_privacy_path, "/" ].each { get it; pages << response.body }
    end
    assert_equal KEY, Credential.sole.value
    assert_not_includes [ log, *pages ].join, KEY

    get settings_extension_network_path("pedidos_demo")
    assert_select "[data-extension-key=set]", text: /O Brain não a mostra/
    assert_select "input[type=password]:not([value])"
    delete settings_extension_credential_path("pedidos_demo")
    assert_equal 0, Credential.count
    follow_redirect!
    assert_select "[data-extension-key=missing]"
  end

  test "takes none of it from an agent's token, and has no page for an extension with no hosts" do
    turn_on_package
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }.token
    headers = { "Authorization" => "Bearer #{token}", "X-Brain-Quote" => "pode permitir", "Content-Type" => "application/json", "Accept" => "application/json" }
    reset!
    { post: settings_extension_network_path("pedidos_demo"), patch: settings_extension_credential_path("pedidos_demo"), delete: settings_extension_network_path("pedidos_demo") }.each do |verb, path|
      public_send(verb, path, params: { typed: "ok", credential: { secret: KEY } }.to_json, headers:)
      assert_operator response.status, :>=, 400, "#{verb} #{path}"
    end
    assert_equal [ "asked", 0 ], [ extension.network_state, Credential.count ]

    get dev_session_path
    write_connected(credential: nil)
    read_packages
    allow
    patch settings_extension_credential_path("pedidos_demo"), params: { credential: { secret: KEY } }
    assert_redirected_to settings_path
    assert_equal 0, Credential.count
    [ "processes", "nada_demo" ].each { get settings_extension_network_path(it); assert_redirected_to settings_path, it }
  end

  test "Privacidade lists what went and what was refused under the extension's own title" do
    turn_on_package
    stub_request(:any, /.*/)
    HostNames.leads = { API => HostNames::PUBLIC }
    ask = -> { Brain::Extensions.request("pedidos_demo", "extension.pedidos_demo", "https://#{API}/", payload_class: "owner_text") }
    assert_raises(Outbound::Refused, &ask)
    allow
    ask.call
    get settings_privacy_path
    assert_select "tr", text: /rede da extensão Demo pedidos_demo.*não saiu/m, count: 1
    assert_select "tr", text: /rede da extensão Demo pedidos_demo.*enviado/m, count: 1
    assert_select "[data-privacy-not-sent]", text: /faltava o seu sim.*VPN ou um filtro de DNS/
    assert_select "[data-privacy-summary]", text: "1 envio do Brain para fora desta máquina nos últimos 30 dias."
    HostNames.leads = { API => Socket::ResolutionError.new("não existe") }
    assert_raises(Socket::ResolutionError, &ask)
    get settings_privacy_path
    assert_select "[data-privacy-summary]", { text: "1 envio do Brain para fora desta máquina nos últimos 30 dias." }, "a name that leads nowhere took nothing out"
    assert_no_match(/>\s*extension\./, response.body)
  end

  # Its code may connect by itself (N-05): nothing Brain promises of the others is said of it.
  test "says of a native only what Brain does, on every state, and is reached from the natives' screen" do
    words, own = %w[ package native ].map { |kind| sentences(I18n.t("configurations.extensions.networks.#{kind}")) }
    assert_empty words.keys - own.keys, "each sentence of the package's has the native's"
    assert_empty words.keys.select { words[it] == own[it] }

    a_native
    pages = []
    see = ->(path) { get path; assert_response :success; pages << shown }
    see.call settings_developer_mode_path
    assert_select "li[data-native=caderno]" do
      assert_select "[data-extension-network=asked]", text: /Rede pelo Brain:\s+ainda sem o seu sim\s+#{Regexp.escape(API)} · #{Regexp.escape(PHOTOS)}/
      assert_select "a[href=?]", settings_extension_network_path("caderno"), text: "Ver a rede"
    end
    see.call settings_extension_network_path("caderno")
    assert_select "#natives"
    assert_select "dialog#extension-network a[href=?]", settings_developer_mode_path
    assert_select "dialog [data-extension-network=asked]", text: /o código dela pode se conectar sozinho a qualquer endereço/
    HOSTS.each { |host| assert_select "dialog li", text: host }

    post settings_extension_network_path("caderno")
    pages << shown
    assert_select "dialog#gate-dialog", text: /pode se conectar sozinho a outros, sem este sim.*Permitir que o Brain conecte esta extensão nativa.*#{Regexp.escape(API)}.*o código da extensão pode lê-la.*sai sem aparecer lá.*desligue a extensão/m
    post settings_extension_network_path("caderno"), params: { gate: { ticket: ticket_shown, typed: "ok" } }
    follow_redirect!
    pages << shown
    assert_select "dialog [data-extension-network=allowed]", text: /também pode se conectar sozinho/
    patch settings_extension_credential_path("caderno"), params: { credential: { secret: KEY } }
    follow_redirect!
    pages << shown
    assert_select "[data-extension-key=set]", text: /pode lê-la/
    delete settings_extension_credential_path("caderno")
    follow_redirect!
    pages << shown
    a_native(hosts: [ API ])
    see.call settings_extension_network_path("caderno")
    assert_select "dialog [data-extension-network=changed]"
    delete settings_extension_network_path("caderno")
    follow_redirect!
    pages << shown
    assert_select "#toasts", text: /ainda pode se conectar sozinho/

    package = [ *words.values, I18n.t("gates.acts.extensions.network"), I18n.t("gates.whens.extensions.network") ].flat_map { it.split(/%\{\w+\}|(?<=[.;,]) /) }.map(&:strip).select { it.length > 12 }
    said = own.values.join(" ")
    package.reject { said.include?(it) }.each { |sentence| pages.each { assert_not_includes it, sentence } }
    [ "a nenhum outro", "Nada sai até você permitir", "não há nenhuma" ].each { |promise| assert(pages.none? { it.include?(promise) }, promise) }
    [ "translation missing", "%{" ].each { |broken| assert(pages.none? { it.downcase.include?(broken) }, broken) }
  end

  private
    # A native local extension whose code is loaded, with hosts of its own.
    def a_native(hosts: HOSTS)
      declared = { "egress" => hosts, "credential" => API, "title" => "Caderno do forno" }
      write_native "caderno", manifest: declared
      Brain::Extensions.registry.forget("caderno")
      Brain::Extensions.registry.add(Brain::Extensions::Manifest.parse({ "name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.merge(declared)))
      Extension.find_or_create_by!(name: "caderno") { it.assign_attributes(version: "1.0.0", kind: "native_local", enabled: true) }
    end

    def sentences(words, path = nil) = words.flat_map { |key, said| said.is_a?(Hash) ? sentences(said, [ path, key ].compact.join(".")).to_a : [ [ [ path, key ].compact.join("."), said ] ] }.to_h
    def shown = Nokogiri::HTML(response.body).tap { it.css("script, style").remove }.text.squish

    def extension = Extension.find_by!(name: "pedidos_demo")
    def allow = in_person { extension.allow_network }
    def ticket_shown = css_select("input[name='gate[ticket]']").first["value"]

    def logging
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :debug }
      loggers = [ ActionController::Base, ActiveRecord::Base ].to_h { [ it, it.logger ] }
      loggers.each_key { it.logger = logger }
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      loggers&.each { |owner, original| owner.logger = original }
    end
end
