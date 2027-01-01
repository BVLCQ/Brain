require "test_helper"
require "support/package_fixtures"

# Privacidade lists exactly the destinations the policy allows (P6-08, J-07, H-06). The truth is Outbound::Policy, asked here about
# every host this suite knows and with none of the page's code (Outbound::Reach, Configurations::Privacy): a destination it lets
# through and the page does not say, or one the page says and it refuses, is red, in each door, memory and extension state.
class DestinationsTest < ActionDispatch::IntegrationTest
  include PackageFixtures, NativeFixtures, FakeDrive

  # Built from its octets: the data gate (script/data-gate) refuses a literal IPv4 address.
  LAN = [ 192, 168, 0, 20 ].join(".")
  API, PHOTOS = PackageFixtures::HOSTS
  # Of nobody's: only the purpose whose address he types may go there.
  FOREIGN = %w[ forno-demo.com git.forno-demo.com api.slack.com oauth2.googleapis.com www.googleapis.com ].freeze
  HOSTS_ASKED = [ *FOREIGN, LAN, "memoria.forno-demo.example", API, PHOTOS, "vetores.forno-demo.com", "api.github.com", "github.com", "objects.githubusercontent.com",
    "release-assets.githubusercontent.com", "raw.githubusercontent.com", *Memory::Runtime::Installer.hosts, *MemorySetup::Catalog::VENDORS.flat_map(&:hosts) ].uniq.freeze
  ANYWHERE = "extensions.repository"
  AT = "2026-12-14T10:00:00-03:00"

  setup do
    @before = loaded_now
    write_connected
    read_packages
    get dev_session_path
  end

  teardown do
    Rails.configuration.x.demo = false
    put_back(@before)
  end

  test "lists what the policy allows in each memory mode, by each kind of provider" do
    cloud = { "llm" => "anthropic", "embeddings" => "openai", "reranker" => "cohere", "decider" => "typesafe" }
    { "none saved" => nil,
      "none" => { mode: "none", providers: cloud, consents: all_slots },
      "embed, here" => { mode: "embed" },
      "embed, outside" => { mode: "embed", providers: cloud, consents: all_slots },
      "embed, never consented" => { mode: "embed", providers: cloud },
      "full, outside" => { mode: "full", providers: cloud, consents: all_slots },
      "full, one consent" => { mode: "full", providers: cloud, consents: { "llm" => AT } },
      "embed, his own address" => { mode: "embed", providers: { "embeddings" => "custom" }, base_urls: { "embeddings" => "https://vetores.forno-demo.com/v1" }, slot_models: { "embeddings" => "vetor-demo" }, consents: { "embeddings" => AT } },
      "embed, his network" => { mode: "embed", providers: { "embeddings" => "custom" }, base_urls: { "embeddings" => "http://#{LAN}:8890/v1" }, slot_models: { "embeddings" => "vetor-demo" }, consents: { "embeddings" => AT } }
    }.each do |state, setup|
      MemorySetup.delete_all
      MemorySetup.create!(setup) if setup
      assert_page_is_the_policy state
    end

    assert_includes listed, [ "memory.embeddings", LAN ], "the last state opened the slot"

    # A server that is not Brain's (P5-14): it alone, for the providers chosen here are not asked while the memory is there.
    { "his other server" => "https://memoria.forno-demo.example", "his other server, on his network" => "http://#{LAN}" }.each do |state, url|
      there = { "server" => { "at" => AT, "url" => url, "bank" => "brain-0123456789ab", "here" => { "mode" => "full" } } }
      MemorySetup.delete_all
      MemorySetup.create!(mode: "embed", providers: cloud, consents: all_slots.except("decider").merge(there))
      assert_page_is_the_policy state
      assert_equal [ [ "memory.server", URI(url).host ] ], listed.select { |purpose, _| purpose.start_with?("memory.") && purpose != "memory.models_catalog" }
      assert_select "[data-place='memory.server']", text: /cada pergunta feita à memória/
      assert_select "[data-consent=memory]", text: /você escolheu #{Regexp.escape(URI(url).host)}/
    end
  end

  test "lists the hosts of an extension only while it is on and he said yes to them" do
    assert_page_is_the_policy "off"
    turn_on_package
    assert_page_is_the_policy "asked"
    assert_empty listed.select { |purpose, _| purpose == "extension.pedidos_demo" }
    assert_select "[data-network=pedidos_demo]", text: /ainda sem o seu sim/

    in_person { package.allow_network }
    assert_page_is_the_policy "allowed"
    assert_equal [ API, PHOTOS ].sort, listed.filter_map { |purpose, host| host if purpose == "extension.pedidos_demo" }.sort
    assert_select "[data-place='extension.pedidos_demo'] .b-theirs", text: "“Demo pedidos_demo”"
    assert_select "[data-consent=network-pedidos_demo]", count: 1

    write_connected(hosts: [ API, "novo.forno-demo.com" ])
    read_packages
    assert_page_is_the_policy "changed"
    assert_empty listed.select { |purpose, _| purpose == "extension.pedidos_demo" }

    acting_as(:owner) { package.update_columns(enabled: false) }
    assert_page_is_the_policy "off again"
    assert_select "[data-networks-off]", text: /\AMais 1 extensão desligada/
  end

  test "lists the hosts of a native extension by the same rule" do
    declared = { "egress" => [ API ], "title" => "Caderno do forno" }
    write_native("caderno", manifest: declared)
    Brain::Extensions.registry.forget("caderno")
    Brain::Extensions.registry.add(Brain::Extensions::Manifest.parse({ "name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.merge(declared)))
    native = Extension.create!(name: "caderno", version: "1.0.0", kind: "native_local", enabled: true)
    assert_page_is_the_policy "asked"

    in_person { native.allow_network }
    assert_page_is_the_policy "allowed"
    assert_includes listed, [ "extension.caderno", API ]
  end

  # A door that goes out by the agent opens no connection of Brain's, so its place names no host; it is there while a run may pass.
  test "lists each door the agent carries while it is open, and none that is off, void or of an extension that is off" do
    declared = DoorSetting.declared
    declared.each_value { |extension| Extension.find_or_initialize_by(name: extension).update!(version: "1.0.0", kind: "official", enabled: true) }
    assert_page_is_the_policy "every door off"
    assert_empty doors_listed

    declared.each_key { |door| acting_as(:owner) { DoorSetting.find_or_initialize_by(door:).turn_on } }
    assert_page_is_the_policy "every door on"
    assert_equal declared.keys.sort, doors_listed
    assert_select "[data-place='door.docs']", text: /Google Docs.*pelo conector do agente Claude Code/m

    DoorSetting.find_by!(door: "docs").update_columns(declaration_fingerprint: nil)
    Extension.find_by!(name: "focus").update_columns(enabled: false)
    assert_page_is_the_policy "one void, one of an extension that is off"
    assert_equal (declared.keys - %w[ docs focus ]).sort, doors_listed
  end

  test "puts a folder on the side it is on, by the service that takes it out" do
    get settings_privacy_path
    %w[ exports backup ].each { assert_select "[data-privacy-side=here] [data-place='folder.#{it}']", text: /Na pasta de dados do Brain/ }
    assert_select "[data-privacy-side=unsure]", { count: 0 }, "no folder of his, nothing to doubt"

    cloud = "/srv/forno-demo/Library/CloudStorage/GoogleDrive-demo/Exportações"
    Preference.current.tap { it.export_defaults = { "exports" => { "folder" => cloud } } }.save!
    goals(:sem_sustos).update_columns(export_folder: "/srv/forno-demo/Dropbox/objetivo")
    get settings_privacy_path
    assert_select "[data-privacy-side=here] [data-place^='folder.']", count: 1
    assert_select "[data-privacy-side=outside] [data-place='folder.exports']", text: /“Exportações”.*Quem leva é o Google Drive/m
    assert_select "[data-privacy-side=outside] [data-place='folder.goal.#{goals(:sem_sustos).code}']", text: /Dropbox/
    assert_no_match %r{/srv/forno-demo}, response.body, "a folder is said by its name"
  end

  # ADR-0025 item 12: of a folder it does not know, Brain says that it cannot tell, and never that it stays.
  test "says of a folder it does not know that nobody can tell, on neither side and before both" do
    [ File.join(Dir.home, "Documents"), File.join(Dir.home, "Desktop"), File.join(Dir.home, "Sync"), "/Volumes/nas" ].each do |folder|
      Preference.current.tap { it.export_defaults = { "exports" => { "folder" => folder }, "backup" => Backup::Settings.new({}).state.merge("folder" => folder) } }.save!
      goals(:sem_sustos).update_columns(export_folder: folder)
      get settings_privacy_path

      said = [ "exports", "goal.#{goals(:sem_sustos).code}", "backup" ].map { "folder.#{it}" }.sort
      assert_equal said, css_select("[data-privacy-side=unsure] [data-place]").map { it["data-place"] }.sort, folder
      assert_equal said, css_select("[data-place^='folder.']").map { it["data-place"] }.sort, "#{folder}: once each"
      assert_select "[data-privacy-side=unsure]", text: /não sabe se algo copia os arquivos para fora.*Mesa e Documentos.*uma pasta de rede fica em outro computador/m
      assert_select "[data-privacy-side=unsure] [data-place='folder.exports']", text: /“#{File.basename(folder)}”.*Numa pasta que você escolheu/m
      assert_select "[data-privacy-side=unsure] .badge-success", count: 0
      assert_equal %w[ unsure here outside ], css_select("[data-privacy-side]").map { it["data-privacy-side"] }
    end
  end

  test "says of Brain's own folder what is true of the place he put his data in" do
    Health::Checks.machine.data_dir_usual = false
    get settings_privacy_path
    assert_select "[data-privacy-side=unsure] [data-place='folder.exports']", text: /Na pasta de dados do Brain/
    assert_select "[data-privacy-side=here] [data-place^='folder.']", count: 0

    Health::Checks.machine.data_dir = Pathname(Dir.mktmpdir("dados-demo-")).join("Dropbox").tap(&:mkpath)
    get settings_privacy_path
    assert_select "[data-privacy-side=outside] [data-place='folder.backup']", text: /Quem leva é o Dropbox/
  end

  test "lists no destination in the demo, where the policy allows none" do
    Rails.configuration.x.demo = true
    assert_empty listed
    assert_empty allowed
  end

  test "says once what passes by no register, and counts the calls of 30 days on each side" do
    [ [ "update.check", "api.github.com", "remote", 1.day ], [ "update.check", "api.github.com", "remote", 31.days ], [ "memory.server", "127.0.0.1", "local", 1.day ] ].each do |purpose, host, classification, ago|
      EgressEntry.create!(purpose:, host:, classification:, allowed: true, bytes_out: 0, payload_class: "none", created_at: ago.ago)
    end
    EgressEntry.create!(purpose: "update.check", host: "api.github.com", classification: "remote", allowed: false, bytes_out: 0, payload_class: "none")
    get settings_privacy_path

    assert_select "[data-place=updates]", text: /1 chamada em 30 dias/
    assert_select "[data-place=computer]", text: /1 chamada em 30 dias/
    assert_select "[data-privacy-stayed]", text: "E 1 chamada a um programa desta máquina."
    assert_equal %w[ memory agents phones repositories programs ], css_select("[data-privacy-other]").map { it["data-privacy-other"] }
    assert_select "[data-privacy-other=memory]", text: /no modo completo, ele manda sozinho ao provedor que você escolheu os textos que você deixou o modelo de IA ler/
    assert_no_match(/translation.missing/i, response.body)
  end

  # The row is written before the call goes, and never after: what came of it nobody wrote down.
  test "says that enviado is no word on whether it arrived, over a call that had no answer" do
    get settings_privacy_path
    assert_select "[data-privacy-sent]", 0

    EgressEntry.create!(purpose: "update.check", host: "api.github.com", classification: "remote", allowed: false, bytes_out: 0, payload_class: "none")
    get settings_privacy_path
    assert_select "[data-privacy-sent]", 0, "nothing there was sent"

    stub_request(:any, /.*/).to_timeout
    assert_raises(Net::OpenTimeout) { Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none") }
    get settings_privacy_path
    assert_select "tr[data-egress=local] td:last-child", text: "enviado", count: 1
    assert_select "[data-privacy-sent]", text: /o Brain fez a chamada, ou entregou o pedido ao seu agente, por uma porta\. A linha é escrita antes.*não diz se chegou nem se teve resposta/, count: 1
  end

  # A door's run is no call of Brain's: it handed the payload to his agent, whose connector takes it (ADR-0007).
  test "says what enviado is over the run of a door alone, which made no call" do
    acting_as(:unattended) do
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("# Relatório da semana"), harness: harnesses(:claude_code),
        tools: %w[ mcp__claude_ai_Google_Drive__create_file ], approval: nil)
    end
    get settings_privacy_path

    assert_select "tr[data-egress-door=docs] td:last-child", text: "enviado", count: 1
    assert_select "[data-privacy-sent]", text: /ou entregou o pedido ao seu agente, por uma porta/, count: 1
  end

  test "says who opened each memory provider while memory runs, in each mode" do
    extensions(:hindsight).update!(enabled: true)
    %w[ embed full ].each do |mode|
      MemorySetup.delete_all
      MemorySetup.create!(mode:, providers: { "llm" => "anthropic", "embeddings" => "openai", "reranker" => "cohere", "decider" => "typesafe" }, consents: all_slots)
      assert_page_is_the_policy "memory on, #{mode}"
      slots = mode == "full" ? %w[ llm embeddings reranker ] : %w[ embeddings reranker ]
      slots.each { assert_select "[data-place='memory.#{it}']", { text: /Aberto pela sua escolha do provedor, em Memória\. O que o servidor/ }, "#{mode} #{it}" }
      assert_select "[data-place='memory.decider']", text: /Aberto pelo seu ok, em Memória/
      assert_no_match(/ninguém usa agora/, response.body, mode)
    end
  end

  # The embed mode with the vectors made here still sends his texts out by the server, when what reorders them is outside.
  test "says that the memory server sends his texts to a reranker outside in embed mode, with the vectors made here" do
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", providers: { "reranker" => "cohere" }, consents: { "reranker" => AT })
    assert_page_is_the_policy "embed, the reranker alone outside"

    assert_equal %w[ memory.reranker ], css_select("[data-privacy-side=outside] [data-place^='memory.']").map { it["data-place"] }
    assert_select "[data-privacy-other=memory]", text: /no modo embed também, se os vetores ou a reordenação forem feitos fora/
    assert_select "[data-privacy-by-server]", text: /cohere.*é o próprio servidor de memória/m
  end

  test "lists each yes he gave, by what it is of, and none he did not give" do
    get settings_privacy_path
    assert_empty consents
    assert_select "#privacy-consents ~ p", text: /\ANenhum ainda/

    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai", "decider" => "typesafe" }, consents: { "embeddings" => AT, "decider" => AT })
    extensions(:hindsight).update!(enabled: true)
    open_the_drive
    acting_as(:owner) { DoorSetting.new(door: "docs").turn_on }
    get settings_privacy_path
    assert_equal [ "doors-docs", "doors-opportunity_drive", "memory", "memory" ], consents
    assert_select "[data-consent=memory]", text: /Decisor da memória.*você digitou ok/m
    assert_select "[data-consent=memory]", text: /Vetores da memória.*você escolheu um provedor de fora/m
    assert_select "[data-consent=doors-docs]", text: /você ligou a porta/

    acting_as(:owner) { Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.sync" }.call({}) } }
    get settings_privacy_path
    assert_equal [ "door-opportunity_drive", "doors-docs", "doors-opportunity_drive", "memory", "memory" ], consents
    assert_select "[data-consent=door-opportunity_drive]", text: /o sim que você deixou valendo/
    assert_no_match(/a extensão está desligada/, css_select("[aria-labelledby=privacy-consents]").text)
  end

  # Turning an extension off closes what it opened and keeps his yes, which holds again with it (O-07).
  test "lists a yes that is kept while its extension is off, and says so" do
    turn_on_package
    in_person { package.allow_network }
    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" }, consents: { "embeddings" => AT })
    Extension.find_or_initialize_by(name: "google").update!(version: "1.0.0", kind: "official", enabled: true)
    acting_as(:owner) { DoorSetting.new(door: "docs").turn_on }
    Extension.where(name: %w[ google pedidos_demo hindsight ]).update_all(enabled: false)
    assert_page_is_the_policy "every extension off, three yeses kept"

    assert_equal [ "extensions-docs", "memory", "network-pedidos_demo" ], consents
    css_select("[data-consent]").each { assert_match "a extensão está desligada", it.text }
    assert_select "[data-consent=extensions-docs] a[href=?]", settings_extensions_path
    get css_select("[data-consent=network-pedidos_demo] a").sole["href"]
    assert_response :success

    DoorSetting.find_by!(door: "docs").update_columns(declaration_fingerprint: DoorSetting::LEFT_BEHIND)
    get settings_privacy_path
    assert_equal [ "memory", "network-pedidos_demo" ], consents, "a yes to another declaration is not kept"

    DoorSetting.new(door: "caderno_demo", enabled: true, declaration_fingerprint: "sha256:demo").save!(validate: false)
    DoorSetting.new(door: "feedback", enabled: true).save!(validate: false)
    get settings_privacy_path
    assert_equal [ "extensions-caderno_demo", "memory", "network-pedidos_demo" ], consents, "one whose code is not loaded, and no row that has no yes"
    assert_select "[data-consent=extensions-caderno_demo]", text: /Uma porta que não está mais aqui.*a extensão está desligada ou não está mais aqui/m
  end

  test "opens with a consent whose date is no date" do
    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" }, consents: { "embeddings" => "2026-02-31T99:00:00" })
    get settings_privacy_path
    assert_response :success
    assert_equal %w[ memory ], consents
  end

  test "says once, where it lists what stays, that the agents' skill folders get texts of Brain's and none of his data" do
    get settings_privacy_path
    assert_select "[data-privacy-side=here] [data-privacy-skills]", text: /pastas de skills dos seus agentes.*textos do Brain e das extensões, e nenhum dado seu/
  end

  test "says that nothing uses a memory provider while the memory extension is off" do
    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" }, consents: { "embeddings" => AT })
    extensions(:hindsight).update!(enabled: false)
    assert_page_is_the_policy "memory off"
    assert_select "[data-place='memory.embeddings']", text: /a extensão de memória está desligada: ninguém usa agora/
  end

  private
    def all_slots = MemorySetup::SLOTS.index_with { AT }
    def package = Extension.find_by!(name: "pedidos_demo")

    def assert_page_is_the_policy(state)
      said = listed
      assert_equal allowed(HOSTS_ASKED | said.map(&:last)), said, state
      assert_equal local_purposes, purposes_on("here"), "#{state}: on this machine"
      assert_equal in_person { FOREIGN.all? { passes?(ANYWHERE, "https://#{it}/") } }, listed_anywhere, "#{state}: any address of his"
      css_select("[data-privacy-side=outside] [data-place]").each { |place| place["data-hosts"].split.without("*").each { assert_includes place.text, it, "#{state}: said, not only marked" } }
      assert_no_match(/translation.missing/i, response.body, state)
    end

    # What the page says, by the pair: no other pair may be on it.
    def listed
      get settings_privacy_path
      assert_response :success
      css_select("[data-privacy-side=outside] [data-place]").flat_map { it["data-purposes"].split.product(it["data-hosts"].split) }.reject { |_, host| host == "*" }.sort
    end

    def listed_anywhere = css_select("[data-place][data-hosts='*']").map { it["data-purposes"] } == [ ANYWHERE ]
    def consents = css_select("[data-consent]").map { it["data-consent"] }.sort
    def doors_listed = css_select("[data-privacy-side=outside] [data-place^='door.']").map { it["data-place"].delete_prefix("door.") }.sort
    def purposes_on(side) = css_select("[data-privacy-side=#{side}] [data-place]").flat_map { it["data-purposes"].split }.sort

    # What the policy lets through, asked as he, on the page, over each scheme.
    def allowed(hosts = HOSTS_ASKED)
      in_person do
        (purposes - [ ANYWHERE ]).product(hosts).select { |purpose, host| %w[ https http ].any? { passes?(purpose, "#{it}://#{host}/") } }.sort
      end
    end

    def local_purposes = in_person { purposes.select { |purpose| passes?(purpose, "http://localhost:8890/") }.sort }
    def purposes = Outbound::PURPOSES + Extension.pluck(:name).map { "extension.#{it}" }
    def passes?(purpose, url) = Outbound::Policy.new.refusal_for(purpose, Outbound::Destination.new(URI(url))).nil?
end
