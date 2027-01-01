require "test_helper"
require "support/other_memory_server"

# A memory server that is not Brain's (P5-14, P-25, P-30; spec/05 §1b), against two fakes: which addresses Brain takes, what the test finds
# and that it sends nothing of his, who may say yes and to what, where the texts and the key go from then on, and the way back.
class Memory::OtherServerTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, OtherMemoryServer

  test "takes https anywhere and http only here or on his network, with nothing in the address but where it is" do
    { "" => :blank, "memoria.forno-demo.example" => :scheme, "ftp://memoria.forno-demo.example" => :scheme, "https://" => :invalid,
      "https://dona:senha@memoria.forno-demo.example" => :userinfo, "https://memoria.forno-demo.example?chave=1" => :invalid, "https://memoria.forno-demo.example/#a" => :invalid,
      "https://memoria.forno-demo.example/a/../b" => :invalid, "https://memoria.forno-demo.example/%2e%2e/b" => :invalid, "https://memoria.forno-demo.example/\u2028" => :invalid, "https://#{"a" * 2_000}.example" => :invalid,
      "http://memoria.forno-demo.example" => :https, "https://memoria.forno-demo.example" => nil, "https://memoria.forno-demo.example:8443/hindsight" => nil,
      "http://#{LAN}:8899" => nil, "http://127.0.0.1:8899" => nil, "http://localhost:8899" => nil
    }.each do |address, problem|
      problem.nil? ? assert_nil(Memory::OtherServer.problem_of(address), address) : assert_equal(problem, Memory::OtherServer.problem_of(address), address)
    end

    assert_equal :own, other(Memory::Runtime.server_url, key: nil).problem
    assert_equal :key, other(key: "chave com espaço").problem
    assert other("http://#{LAN}:8899").plain?
    assert_not other("http://127.0.0.1:8899").plain?
  end

  test "keeps to the scheme, host, port and path of the address, whoever writes the rest" do
    under = ->(url, base = "#{THERE}/a") { Memory::OtherServer.under?(url, base) }

    assert under.("#{THERE}/a/v1/x")
    assert under.("https://MEMORIA.forno-demo.example:443/a")
    [ "#{THERE}/ab", "#{THERE}/", "http://memoria.forno-demo.example/a", "#{THERE}:8443/a", "https://memoria.forno-demo.example.outra.example/a", "https://x@memoria.forno-demo.example/a", "nada" ].each { assert_not under.(it), it }
  end

  test "finds a good server, having sent nothing of his, and the key only once it was asked for" do
    answer = in_person { other.test }

    assert_equal [ "ready", "1.3.0", false ], [ answer.state, answer.version, answer.open ]
    assert_equal [ "GET" ], @there.heard.map(&:first).uniq
    assert_equal [ nil, nil, KEY ], @there.heard.first(3).map { it[2] }, "the version and the first question go without it"
    assert @there.heard.all? { it.last.empty? }
    texts = Memory::Corpus.new.documents.flat_map { [ it.id, it.title ] }
    assert texts.none? { |text| @there.heard.join(" ").include?(text) }
    assert_equal [ [ "memory.server_test", "memoria.forno-demo.example", true, 0, "none" ] ], EgressEntry.distinct.pluck(:purpose, :host, :allowed, :bytes_out, :payload_class)
    assert_not MemorySetup.current.elsewhere?
    assert_empty @here.heard
  end

  test "says why a server is no good, and gives no proof of it" do
    found = ->(key: KEY) { in_person { other(key:).test }.then { [ it.state, it.proof ] } }

    assert_equal [ "key_missing", nil ], found.(key: nil)
    assert_equal [ "key_refused", nil ], found.(key: "outra-chave-demo") # secret-scan: allow
    %w[ 1.2.9 2.0.0 0.9 ].each do |version|
      @there.version = version
      assert_equal [ "version", nil ], found.(), version
    end
    @there.version = "1.12.4"
    assert_equal "ready", found.().first

    { "stranger" => [ { status: 200, body: "<h1>Forno</h1>" }, { status: 200, body: { api_version: 13 }.to_json }, { status: 302, headers: { "Location" => "https://outro.example/version" } }, { status: 500 },
        { status: 200, body: "x" * 300.kilobytes } ] }.each do |state, answers|
      answers.each do |answer|
        stub_request(:get, %r{\A#{THERE}/(?:v1/)?version\z}).to_return(**answer)
        assert_equal [ state, nil ], found.(), answer.to_s.first(80)
      end
    end
    assert_not_requested :any, /outro\.example/
    stub_request(:get, "#{THERE}/version").to_timeout
    assert_equal [ "unanswered", nil ], found.()
  end

  test "says no more of a stranger's version than a version has" do
    { "9.9#{"9" * 500}" => [ "version", "9.999" ], "1.3.0 FALSO: nada muda" => [ "ready", "1.3.0" ], "1.3.0-#{KEY}" => [ "ready", "1.3.0" ], KEY => [ "stranger", nil ] }.each do |version, said|
      @there.version = version
      assert_equal said, in_person { other.test }.then { [ it.state, it.version ] }
    end
  end

  test "finds a server behind a proxy that lets only /v1 through" do
    @there.v1_alone = true

    assert_equal [ "ready", "1.3.0" ], in_person { other.test }.then { [ it.state, it.version ] }
    assert_equal [ "GET /version", "GET /v1/version" ], heard_there.first(2)
    assert_equal [ nil, nil ], @there.heard.first(2).map { it[2] }
  end

  test "says that a server with its knowledge banks off has no place for his documents, before anything goes" do
    @there.features = { bank_config_api: true, knowledge_banks: false }
    answer = in_person { other.test }
    assert_equal [ "no_knowledge", nil ], [ answer.state, answer.proof ]
    assert_equal [ "GET /version" ], heard_there

    @there.features = nil
    assert_equal "ready", in_person { other.test }.state, "one that does not say is asked for what it has"
  end

  test "fills a server whose settings API is off, for its banks are made as Brain wants them" do
    @there.settings_api = false
    @there.features = { bank_config_api: false, knowledge_banks: true }

    setup = move_there
    sync_all
    assert_equal 0, Memory::Sync.new.missing.values.sum
    assert_equal({ "retain_extraction_mode" => "chunks", "enable_observations" => false }, @there.banks.dig(setup.server_bank, :config))
    assert_empty heard_there.grep(/PATCH/)
  end

  test "says a certificate that is not good as what it is, and sends nothing" do
    stub_request(:any, %r{\A#{THERE}/}).to_raise(OpenSSL::SSL::SSLError.new("certificate verify failed (self-signed certificate)"))

    assert_equal [ "insecure", nil ], in_person { other.test }.then { [ it.state, it.proof ] }
    assert_match "certificado", I18n.t("memory.other_server.answers.insecure", host: "x")

    WebMock.reset!
    stub_request(:any, %r{\A#{THERE}/}).to_rack(@there)
    move_there
    stub_request(:any, %r{\A#{THERE}/}).to_raise(OpenSSL::SSL::SSLError.new("certificate has expired"))
    watch
    assert_match "não tem mais uma conexão segura", Memory::OtherServer::Standing.new.to_s
  end

  test "sends the key to no server that did not show itself as one" do
    stub_request(:any, %r{\A#{THERE}/}).to_return(status: 200, body: "<h1>Forno</h1>")

    in_person { other.test }

    assert_not_requested :any, /forno-demo/, headers: { "Authorization" => /./ }
  end

  test "refuses a bank with somebody's documents in it, of either kind" do
    { %r{/v1/default/banks/brain-\h{12}/documents} => "memory", %r{/v1/default/knowledge-banks/brain-\h{12}-knowledge/documents} => "knowledge" }.each do |path, bank|
      full = stub_request(:get, path).to_return(status: 200, body: { items: [ { id: "DEC-0001" } ], total: 1 }.to_json)
      assert_equal [ "occupied", nil ], in_person { other.test }.then { [ it.state, it.proof ] }, bank
      remove_request_stub(full)
    end
    assert_equal "ready", in_person { other.test }.state
  end

  test "says a server with no key is open" do
    @there.key = nil

    assert in_person { other(key: nil).test }.open
  end

  test "sends the memory there from then on, with the key, and never again to this computer's" do
    setup = move_there

    assert_equal [ "embed", THERE, "memoria.forno-demo.example" ], [ setup.mode, setup.server_url, setup.server_host ]
    assert_match Memory::OtherServer::BANK, setup.server_bank
    sync_all

    documents = Memory::Corpus.new.documents
    assert_equal documents.select { it.bank == "memory" }.map(&:id).sort, @there.banks.fetch(setup.server_bank)[:documents].keys.sort
    assert_equal documents.select { it.bank == "knowledge" }.map(&:id).sort, @there.knowledge_banks.fetch("#{setup.server_bank}-knowledge").keys.sort
    assert_not @there.banks.key?("brain")
    assert_equal [ KEY ], @there.heard.drop_while { it[2].nil? }.select { it.first == "POST" }.map { it[2] }.uniq
    assert_empty @here.heard

    @there.heard.clear
    recalled = in_person { Memory::Router.new.recall("Quando fecha na véspera de Natal?") }
    assert_includes heard_there, "POST /v1/default/banks/#{setup.server_bank}/memories/recall"
    assert_equal KEY, @there.heard.last[2]
    assert_not_includes Memory::Recall::UNREACHED, recalled.legs["memory"]
    assert_empty @here.heard
    assert EgressEntry.where(purpose: "memory.server").all? { it.host == "memoria.forno-demo.example" && it.classification == "remote" }
  end

  test "records his yes with where to, and no key anywhere but the credential" do
    setup = move_there

    event = setup.events.find_by!(action: "memory_setup_server_chosen")
    assert_equal [ "memoria.forno-demo.example", nil, setup.server_bank, false, false, false, true ],
      event.particulars.values_at("host", "before", "bank", "network", "here", "plain", "key")
    assert_equal "owner", event.presence
    assert_equal KEY, Credential.find_by!(key: "memory.server").value
    assert_no_match KEY, [ Event.all.map { it.attributes.to_json }, setup.to_json, setup.snapshot.inspect, EgressEntry.all.to_json ].join
  end

  test "is his in person: not relayed, not an agent's, not unattended, not the system's" do
    proof = in_person { other.test }.proof

    %i[ agent relay unattended system ].each do |voice|
      acting_as(voice) do
        assert_raises(Brain::Error::ForbiddenPresence, voice.to_s) { other.test }
        assert_raises(Brain::Error::ForbiddenPresence, voice.to_s) { other.use(proof) }
      end
    end
    Current.set(presence: "owner", via: "phone") do
      assert_equal "phone", Current.voice
      assert_raises(Brain::Error::ForbiddenPresence) { other.use(proof) }
    end
    assert_not MemorySetup.current.elsewhere?
  end

  test "comes back by nobody's word but his" do
    move_there

    %i[ agent relay unattended system ].each { |voice| acting_as(voice) { assert_raises(Brain::Error::ForbiddenPresence, voice.to_s) { Memory::OtherServer.leave } } }
    %i[ agent unattended ].each { |voice| acting_as(voice) { assert_raises(Brain::Error, voice.to_s) { Memory::OtherServer.leave(mode: "none") } } }
    assert MemorySetup.current.elsewhere?

    let_agents_bring_all
    acting_as(:relay) { MemorySetup.current.configure(mode: "none") }
    assert_equal [ false, "none", nil ], [ MemorySetup.current.elsewhere?, MemorySetup.current.mode, MemorySetup.server_key ], "off sends nothing, so his words are enough"
  end

  test "takes the yes only for exactly what was tested" do
    proof = in_person { other.test }.proof
    untested = lambda do |server, given = proof|
      error = in_person { assert_raises(Brain::Error::Validation) { server.use(given) } }
      assert_match "Teste de novo", error.message
      assert_not MemorySetup.current.elsewhere?
    end

    untested.(other("#{THERE}/outro"))
    untested.(other(key: "outra-chave-demo")) # secret-scan: allow
    untested.(other(key: nil))
    [ nil, "", "x", "#{proof}x", { "bank" => "x" } ].each { |given| untested.(other, given) }
    travel(31.minutes) { untested.(other) }

    in_person { other.use(proof) }
    assert MemorySetup.current.elsewhere?
  end

  test "refuses a test made before another tab changed the server" do
    first = in_person { other.test }.proof
    move_there

    error = in_person { assert_raises(Brain::Error::Validation) { other.use(first) } }
    assert_match "Teste de novo", error.message
  end

  test "takes each yes once: not after he came back, nor after he used it" do
    proof = in_person { other.test }.proof
    in_person { other.use(proof) }
    first = MemorySetup.current.server_bank
    refused = -> { in_person { assert_raises(Brain::Error::Validation) { other.use(proof) } }.then { assert_match "Teste de novo", it.message } }

    refused.()
    in_person { Memory::OtherServer.leave }
    refused.()
    assert_not MemorySetup.current.elsewhere?
    assert_not_equal first, move_there.server_bank, "the same address again is another bank there"

    in_person { Memory::OtherServer.leave }
    unused = in_person { other.test }.proof
    move_there
    in_person { Memory::OtherServer.leave }
    in_person { assert_raises(Brain::Error::Validation) { other.use(unused) } }
  end

  test "changes the key alone and sends nothing again, and another address takes the key away" do
    before = move_there
    sync_all
    stored = Memory::Document.told.count
    @there.key = "chave-trocada-demo-0015" # secret-scan: allow

    after = move_there(key: "chave-trocada-demo-0015") # secret-scan: allow
    assert_equal [ before.server_bank, stored ], [ after.server_bank, Memory::Document.told.count ]
    assert_equal "chave-trocada-demo-0015", MemorySetup.server_key

    other_place = FakeHindsight.new
    stub_request(:any, %r{\Ahttps://forno-demo\.example/}).to_rack(other_place)
    moved = move_there("https://forno-demo.example", key: nil)
    assert_nil MemorySetup.server_key
    assert_not_equal before.server_bank, moved.server_bank
    assert_equal 0, Memory::Document.told.count, "its bank there is empty"
    assert other_place.heard.all? { it[2].nil? }, "the first server's key never goes to the second"
    assert_equal "embed", moved.mode_here
  end

  test "comes back to this computer as it was, sends only what changed, and clears the key" do
    in_person { MemorySetup.current.configure(mode: "embed") }
    sync_all
    held = Memory::Document.told.count
    @here.heard.clear
    move_there
    sync_all
    assert_empty @here.heard
    in_person { decisions(:vespera_natal).update!(rationale: "Os padeiros passam a noite com as famílias.") }
    @there.heard.clear

    in_person { Memory::OtherServer.leave }

    setup = MemorySetup.current
    assert_equal [ false, "embed", nil ], [ setup.elsewhere?, setup.mode, MemorySetup.server_key ]
    assert_equal held, Memory::Document.told.count
    sync_all
    sent = @here.heard.select { it.first == "POST" }.flat_map { JSON.parse(it.last)["items"].to_a.map { |item| item["document_id"] } }.compact
    assert_equal [ "DEC-0903" ], sent.uniq
    assert_empty @there.heard, "nothing is asked of the one he left"
    assert_equal "memoria.forno-demo.example", setup.events.find_by!(action: "memory_setup_server_left").particulars["host"]
  end

  test "goes nowhere while a sync will not stop, and says so" do
    proof = in_person { other.test }.proof
    Memory::Runtime::Lock.new(@machine.data_dir, Memory::Sync::LOCK).hold do
      error = in_person { assert_raises(Brain::Error::Validation) { other.use(proof) } }
      assert_match "ainda está mandando", error.message
    end
    assert_not MemorySetup.current.elsewhere?
  end

  test "stops a sync at work between two batches" do
    move_there
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new
    Memory::Sync.store.write(Memory::Sync::STOP_KEY, true)

    acting_as(:system) { Memory::Sync.new.run }

    assert_empty @there.heard.select { it.first == "POST" && it[1].match?(/memories|ingest/) }
    Memory::Sync.taking_over { assert_not Memory::Sync.told_to_stop?, "the next one runs" }
  end

  test "notes a server that went away since when, falls back to no other, and sends what waited when it is back" do
    move_there
    stub_request(:any, %r{\A#{THERE}/}).to_timeout
    at = Time.zone.local(2026, 12, 14, 14, 2)
    travel_to(at) { watch }
    travel_to(at + 10.minutes) { watch }

    standing = Memory::OtherServer::Standing.new
    assert_equal [ "unanswered", at, Memory::Corpus.new.documents.size ], [ standing.problem, standing.since, standing.waiting ]
    finding = Health::Checks.memory
    assert_equal [ "aviso", nil ], [ finding.level, finding.fix ]
    assert_match "memoria.forno-demo.example não responde", finding.cause
    assert_empty Run.where("kind LIKE 'memory_%'")
    acting_as(:system) { Memory::Sync.new.run }
    assert_empty @here.heard
    assert Memory::Document.told.where.not(retry_at: nil).exists?

    stub_request(:any, %r{\A#{THERE}/}).to_rack(@there)
    watch
    assert_nil Memory::OtherServer::Standing.new.problem
    assert_not Memory::Document.told.where.not(retry_at: nil).exists?
  end

  test "starts no job of this computer's server meanwhile" do
    move_there

    in_person do
      (Memory::Runtime::Kinds.names - Memory::Runtime::Kinds::ANYWHERE).each do |kind|
        error = assert_raises(Brain::Error, kind) { Run.start(kind.to_sym) }
        assert_match "fica como você deixou", error.message, kind
      end
      assert_raises(Brain::Error::Validation) { Memory::SetupJobs.available! }
    end
  end

  private
    def watch = acting_as(:system) { Services::Watch.run }
end
