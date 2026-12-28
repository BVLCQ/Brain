require "test_helper"
require "support/package_fixtures"

# A request of an extension over its own network (P7-03b, R4, R8): only while it is on and his yes stands, only to a host he read,
# to an address of the internet, with its key for one host alone; each one, refused or not, is in the register.
class Brain::Extensions::OwnNetworkTest < ActiveSupport::TestCase
  include PackageFixtures

  KEY = "chave-demo-pedidos-0001" # secret-scan: allow
  API, PHOTOS = PackageFixtures::HOSTS
  URL = "https://#{API}/pedidos"

  setup do
    @before = loaded_now
    write_connected
    read_packages
    turn_on_package
    HostNames.leads = HOSTS.index_with(HostNames::PUBLIC)
    @sent = stub_request(:any, /.*/).to_return(body: "[]")
  end

  teardown { put_back(@before) }

  test "goes once he said yes, and is listed" do
    allow
    assert_equal "[]", ask(URL, method: :post, body: "pão").body
    assert_requested :post, URL, body: "pão"
    assert_equal [ [ API, "remote", true, 4, "owner_text" ] ], register
  end

  test "is refused with his yes missing, taken back or left behind, and with the extension off or gone; the name is not even asked" do
    assert_refused :network_unasked, URL
    allow
    acting_as(:owner) { extension.close_network }
    assert_refused :network_unasked, URL

    allow
    write_connected(hosts: [ *HOSTS, "loja.forno-demo.example" ])
    read_packages
    [ URL, "https://loja.forno-demo.example/" ].each { assert_refused :network_unasked, it }

    allow
    acting_as(:owner) { extension.turn_off }
    assert_refused :purpose_off, URL, by: Outbound
    assert_equal :extension_off, assert_raises(Brain::Extensions::Refused) { ask(URL) }.reason
    acting_as(:owner) { extension.remove }
    assert_refused :purpose_off, URL, by: Outbound
    assert_empty HostNames.asked
  end

  test "is refused to every way round the hosts he read" do
    allow
    { "https://outra.example/" => :host_undeclared, "https://x.#{API}/" => :host_undeclared, "https://#{API}.outra.example/" => :host_undeclared, "https://#{API}./" => :host_undeclared,
      "https://xn--po-via.example/" => :host_undeclared, "http://#{API}/" => :https_alone, "https://#{API}:8443/" => :https_alone, "http://#{API}:443/" => :https_alone,
      "https://127.0.0.1/" => :host_undeclared, "http://127.0.0.1:3000/" => :https_alone, "https://localhost/" => :host_undeclared, "https://[::1]/" => :host_undeclared,
      "https://#{HostNames::PRIVATE}/" => :host_undeclared }.each { |url, reason| assert_refused reason, url }
    assert_empty HostNames.asked

    [ "https://#{"voce"}:x@#{API}/", "https://#{API}\\@outra.example/", "https://pão.example/", "ftp://#{API}/", "/pedidos" ].each do |url|
      assert_raises(ArgumentError, URI::InvalidURIError, url) { ask(url) }
    end
    assert_not_requested @sent
    ask("https://#{API.upcase}/")
  end

  test "is refused when the name leads to a network that is not the internet, whatever else it leads to" do
    allow
    [ HostNames::PRIVATE, [ HostNames::PUBLIC, HostNames::PRIVATE ], "::1", [] ].each do |leads|
      HostNames.leads[API] = leads
      assert_refused :private_address, URL
    end
  end

  test "connects to the very address it judged, by no proxy, and asks the name once" do
    allow
    [ nil, "http://proxy.outra.example:3128" ].each do |proxy|
      HostNames.asked.clear
      started = starting(proxy) { ask(URL) }
      assert_equal [ [ API, 443, nil, HostNames::PUBLIC, true ] ], started
      assert_equal [ API ], HostNames.asked
    end
  end

  test "a name that leads nowhere is listed as what did not leave, and fails as a call that did not connect" do
    allow
    HostNames.leads[API] = Socket::ResolutionError.new("não existe")
    assert_raises(*Outbound::NETWORK_ERRORS) { ask(URL, method: :post, body: "pão") }
    assert_not_requested @sent
    assert_equal [ [ API, "remote", false, 0, "owner_text" ] ], register
  end

  # The name takes up to five seconds to answer, on another thread than the page's, whose writes this one's query cache does not see.
  test "asks again once the name has answered: his yes taken back, the extension off or its hosts changed meanwhile" do
    elsewhere = ->(sql) { ActiveRecord::Base.connection.raw_connection.execute(sql) }
    closing = "INSERT INTO events (action, eventable_type, eventable_id, prov, source, occurred_on, created_at, presence, actor_kind, particulars) " \
      "SELECT 'extension_egress_closed', eventable_type, eventable_id, prov, source, occurred_on, created_at, presence, actor_kind, '{}' FROM events ORDER BY id DESC LIMIT 1"
    { -> { elsewhere.call(closing) } => :network_unasked, -> { elsewhere.call("UPDATE extensions SET enabled = 0 WHERE name = 'pedidos_demo'") } => :purpose_off,
      -> { write_connected(hosts: [ PHOTOS ]); read_packages } => :host_undeclared }.each do |meanwhile, reason|
      write_connected
      read_packages
      Extension.uncached { turn_on_package }
      allow
      HostNames.asked.clear
      while_the_name_answers(meanwhile) { ApplicationRecord.cache { assert_refused reason, URL, by: Outbound } }
      assert_equal [ API ], HostNames.asked
    end
  end

  test "takes the key as it is once the name has answered: one deleted meanwhile goes nowhere, and one changed goes as it is now" do
    allow
    in_person { extension.give_key(KEY) }
    elsewhere = ->(sql) { ActiveRecord::Base.connection.raw_connection.execute(sql) }
    other = Credential.create!(key: "extension.outra_demo.#{API}", value: "chave-demo-nova-0002") # secret-scan: allow

    while_the_name_answers(-> { elsewhere.call("UPDATE credentials SET value = (SELECT value FROM credentials WHERE id = #{other.id}) WHERE key LIKE 'extension.pedidos%'") }) do
      ApplicationRecord.cache { ask(URL, secret: "own") }
    end
    assert_requested :get, URL, headers: { "Authorization" => "Bearer chave-demo-nova-0002" }, times: 1

    while_the_name_answers(-> { elsewhere.call("DELETE FROM credentials WHERE key LIKE 'extension.pedidos%'") }) do
      assert_equal :credential_missing, assert_raises(Brain::Extensions::Refused) { ApplicationRecord.cache { ask(URL, secret: "own") } }.reason
    end
    assert_requested @sent, times: 1
    assert_equal 1, EgressEntry.count, "what did not leave for want of a key is an error to the extension, and no call"
  end

  test "names no other host in its headers, with its key or with none" do
    allow
    in_person { extension.give_key(KEY) }
    [ { "Host" => "outra.example" }, { host: "outra.example" }, { "HOST" => "outra.example" }, [ [ "Accept", "a" ], [ "host", "outra.example" ] ], { "X-Forwarded-Host" => "outra.example" },
      { ":authority" => "outra.example" }, { "Proxy-Authorization" => "x" }, { "Content-Length" => "0" }, { "Transfer-Encoding" => "chunked" }, { "Authorization " => "Bearer forjada" } ].each do |headers|
      [ {}, { secret: "own" } ].each do |with|
        error = assert_raises(ArgumentError, headers.inspect) { ask(URL, headers:, **with) }
        assert_no_match(/#{KEY}|outra\.example|forjada/, error.message)
      end
    end
    assert_not_requested @sent
    assert_empty EgressEntry.all

    ask(URL, secret: "own", headers: [ [ "AUTHORIZATION", "Bearer forjada" ], [ :authorization, "Bearer outra" ], [ "Accept", "a" ] ])
    assert_requested(:get, URL, times: 1) { |request| request.headers.slice("Authorization", "Accept", "Host") == { "Authorization" => "Bearer #{KEY}", "Accept" => "a" }.merge(request.headers.slice("Host")) }
  end

  test "sends him to the natives' screen for a native's yes" do
    allow
    extension.update_columns(kind: "native_local")
    Brain::Extensions.registry.packages.delete("pedidos_demo")
    assert_refused :native_unasked, URL
    assert_match(/Modo desenvolvedor/, assert_raises(Outbound::Refused) { ask(URL) }.message)
  end

  test "judges each hop of a redirect again" do
    allow
    { "https://outra.example/" => :host_undeclared, "http://#{API}/" => :https_alone, "https://#{PHOTOS}/" => :private_address }.each do |to, reason|
      HostNames.leads[PHOTOS] = HostNames::PRIVATE
      stub_request(:get, URL).to_return(status: 302, headers: { "Location" => to })
      assert_equal reason, assert_raises(Outbound::Refused, to) { Outbound.get("extension.pedidos_demo", URL, payload_class: "none") }.reason
      assert_not_requested :get, to
    end
  end

  test "carries its key to the declared host alone, over the extension's own header, and says it nowhere" do
    allow
    assert_equal :credential_missing, keyed(URL)
    in_person { extension.give_key(KEY) }
    log = logged { ask(URL, secret: "own", headers: { "authorization" => "Bearer forjada" }) }
    assert_requested :get, URL, headers: { "Authorization" => "Bearer #{KEY}" }
    assert_not_includes [ log, EgressEntry.all.map(&:attributes), Event.all.map(&:attributes) ].join, KEY

    [ "https://#{PHOTOS}/", "https://outra.example/", "http://#{API}/", "https://#{API}:8443/", "https://#{API}.outra.example/", "https://#{"voce"}:x@#{API}/" ].each { assert_equal :credential_host, keyed(it), it }
    ask("https://#{PHOTOS}/")
    assert_not_requested :get, "https://#{PHOTOS}/", headers: { "Authorization" => /./ }
    assert_equal 2, EgressEntry.count, "what is refused for its key never reached Outbound"

    acting_as(:owner) { extension.close_network }
    assert_equal :network_unasked, assert_raises(Outbound::Refused) { ask(URL, secret: "own") }.reason
    assert_requested :any, /.*/, times: 2
  end

  test "is no other extension's: not its purpose, not its key" do
    write_connected("vitrine_demo", hosts: [ API ])
    read_packages
    turn_on_package("vitrine_demo")
    allow
    in_person { extension.give_key(KEY) }
    other = ->(purpose, **options) { Brain::Extensions.request("vitrine_demo", purpose, URL, payload_class: "none", **options) }

    assert_equal :outbound_undeclared, assert_raises(Brain::Extensions::Refused) { other.call("extension.pedidos_demo", secret: "own") }.reason
    assert_equal :credential_missing, assert_raises(Brain::Extensions::Refused) { other.call("extension.vitrine_demo", secret: "own") }.reason
    assert_equal :network_unasked, assert_raises(Outbound::Refused) { other.call("extension.vitrine_demo") }.reason
    in_person { Extension.find_by!(name: "vitrine_demo").allow_network }
    assert_equal :credential_missing, assert_raises(Brain::Extensions::Refused) { other.call("extension.vitrine_demo", secret: "own") }.reason
    assert_not_requested @sent
  end

  test "lends its key to no other purpose it has" do
    Brain::Extensions.registry.add(Brain::Extensions::Manifest.parse("name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "egress" => [ API ], "credential" => API, "outbound" => [ "memory.decider" ]))
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)
    Credential.create!(key: "extension.caderno.#{API}", value: KEY)
    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions.request("caderno", "memory.decider", URL, payload_class: "none", secret: "own") }
    assert_equal :secret_foreign, error.reason
    assert_not_requested @sent
  end

  private
    def extension = Extension.find_by!(name: "pedidos_demo")
    def allow = in_person { extension.allow_network }
    def ask(url, **) = Brain::Extensions.request("pedidos_demo", "extension.pedidos_demo", url, payload_class: "owner_text", **)
    def keyed(url) = assert_raises(Brain::Extensions::Refused, url) { ask(url, secret: "own") }.reason
    def register = EgressEntry.order(:id).map { [ it.host, it.classification, it.allowed, it.bytes_out, it.payload_class ] }

    # Refused by Outbound, with its row, and nothing sent.
    def assert_refused(reason, url, by: Brain::Extensions, **options)
      error = assert_difference(-> { EgressEntry.where(allowed: false, bytes_out: 0, purpose: "extension.pedidos_demo").count }, 1, url) do
        assert_raises(Outbound::Refused, url) do
          by == Outbound ? Outbound.request("extension.pedidos_demo", url, payload_class: "none") : ask(url, body: "pão", method: :post, **options)
        end
      end
      assert_equal reason, error.reason, url
      assert_no_match(/translation missing|%\{/i, error.message)
      assert_not_requested @sent
    end

    # Runs `meanwhile` as the name is being asked.
    def while_the_name_answers(meanwhile)
      Outbound::Address.singleton_class.alias_method :public_of_before, :public_of
      Outbound::Address.define_singleton_method(:public_of) { |host, timeout:| public_of_before(host, timeout:).tap { meanwhile.call } }
      yield
    ensure
      Outbound::Address.singleton_class.alias_method :public_of, :public_of_before
      Outbound::Address.singleton_class.remove_method :public_of_before
    end

    # What each connection was asked for: the name, the port, its proxy, the address and whether it is encrypted.
    def starting(proxy)
      before, ENV["https_proxy"] = ENV["https_proxy"], proxy
      started = []
      Net::HTTP.singleton_class.alias_method :start_before, :start
      Net::HTTP.define_singleton_method(:start) do |host, port, via = nil, **options, &block|
        started << [ host, port, via, options[:ipaddr], options[:use_ssl] ]
        start_before(host, port, via, **options, &block)
      end
      yield
      started
    ensure
      ENV["https_proxy"] = before
      Net::HTTP.singleton_class.alias_method :start, :start_before
      Net::HTTP.singleton_class.remove_method :start_before
    end

    def logged
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :debug }
      before, ActiveRecord::Base.logger = ActiveRecord::Base.logger, logger
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      ActiveRecord::Base.logger = before
    end
end
