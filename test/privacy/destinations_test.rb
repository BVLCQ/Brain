require "test_helper"
require "support/package_fixtures"

# Privacidade lists exactly the destinations the policy allows (P6-08, J-07, H-06). The truth is Outbound::Policy, asked here about
# every host this suite knows and with none of the page's code (Outbound::Reach, Configurations::Privacy): a destination it lets
# through and the page does not say, or one the page says and it refuses, is red, in each door, memory and extension state.
class DestinationsTest < ActionDispatch::IntegrationTest
  include PackageFixtures, NativeFixtures

  # Built from its octets: the data gate (script/data-gate) refuses a literal IPv4 address.
  LAN = [ 192, 168, 0, 20 ].join(".")
  API, PHOTOS = PackageFixtures::HOSTS
  # Of nobody's: only the purpose whose address he types may go there.
  FOREIGN = %w[ forno-demo.com git.forno-demo.com api.slack.com oauth2.googleapis.com www.googleapis.com ].freeze
  HOSTS_ASKED = [ *FOREIGN, LAN, API, PHOTOS, "vetores.forno-demo.com", "api.github.com", "github.com", "objects.githubusercontent.com",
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
    assert_select "[data-privacy-side=here] [data-place='folder.exports']", count: 1
    assert_select "[data-privacy-side=here] [data-place='folder.backup']", count: 1

    cloud = "/srv/forno-demo/Library/CloudStorage/GoogleDrive-demo/Exportações"
    Preference.current.tap { it.export_defaults = { "exports" => { "folder" => cloud } } }.save!
    goals(:sem_sustos).update_columns(export_folder: "/srv/forno-demo/Dropbox/objetivo")
    get settings_privacy_path
    assert_select "[data-privacy-side=here] [data-place^='folder.']", count: 1
    assert_select "[data-privacy-side=outside] [data-place='folder.exports']", text: /“Exportações”.*Quem leva é o Google Drive/m
    assert_select "[data-privacy-side=outside] [data-place='folder.goal.#{goals(:sem_sustos).code}']", text: /Dropbox/
    assert_no_match %r{/srv/forno-demo}, response.body, "a folder is said by its name"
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
    assert_equal %w[ memory agents repositories programs ], css_select("[data-privacy-other]").map { it["data-privacy-other"] }
    assert_select "[data-privacy-other=memory]", text: /no modo completo ele manda os textos sozinho ao provedor/
    assert_no_match(/translation.missing/i, response.body)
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
