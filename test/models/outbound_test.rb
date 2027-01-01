require "test_helper"

# The outbound gateway (P1-16, J-07, spec/01 §7): every call names a purpose from the closed list, the policy decides
# before any byte leaves, and every call, allowed or refused, writes its EgressEntry, never its content.
class OutboundTest < ActiveSupport::TestCase
  include HttpTimeouts

  CONSENT = "2026-12-14T10:00:00-03:00"
  EMBEDDINGS = "https://api.forno-demo.com/v1/vetores?modelo=bge-m3"

  test "refuses a remote purpose the settings keep off, before any byte leaves, and lists the refusal" do
    stub_request(:any, /.*/)

    error = assert_raises(Outbound::Refused) do
      Outbound.request("memory.embeddings", EMBEDDINGS, method: :post, body: "fermento natural", payload_class: "owner_text")
    end

    assert_not_requested :any, /.*/
    assert_equal :purpose_off, error.reason
    assert_equal "door_closed", error.code
    assert_equal 403, error.status
    assert_equal({ code: "door_closed", message: error.message, purpose: "memory.embeddings", host: "api.forno-demo.com" }, error.to_h)
    assert_match "api.forno-demo.com", error.message
    assert_equal [ [ "memory.embeddings", "api.forno-demo.com", "remote", false, 0, "owner_text" ] ], register
  end

  test "refuses plain http to a remote host even when its purpose is on" do
    open_memory
    stub_request(:any, /.*/)

    error = assert_raises(Outbound::Refused) do
      Outbound.request("memory.llm", "http://api.forno-demo.com/v1/chat", method: :post, body: "x", payload_class: "owner_text")
    end

    assert_equal :https_required, error.reason
    assert_not_requested :any, /.*/
    assert_equal [ false ], EgressEntry.pluck(:allowed)
  end

  test "sends an allowed call and lists its host, bytes out and payload class, never its content" do
    open_memory
    body = "pão de fermento\u2028natural\u0085"
    sent = stub_request(:post, EMBEDDINGS).with(body:, headers: { "Authorization" => "Bearer chave-demo" }).to_return(body: "{}")

    response = Outbound.request("memory.embeddings", EMBEDDINGS, method: :post, body:, payload_class: "owner_text",
      headers: { "Authorization" => "Bearer chave-demo" })

    assert_requested sent
    assert_equal "{}", response.body
    assert_equal [ [ "memory.embeddings", "api.forno-demo.com", "remote", true, body.bytesize, "owner_text" ] ], register

    stored = EgressEntry.sole.attributes.values.map(&:to_s).join(" ")
    [ "fermento", "vetores", "modelo", "bge-m3", "chave-demo", "Bearer" ].each { assert_no_match it, stored }
  end

  # Whoever adds a provider call inside a write finds out at its first test (#125).
  test "refuses any call made inside a transaction, before anything is sent or listed" do
    open_memory
    stub_request(:any, /.*/)

    [ EMBEDDINGS, "http://127.0.0.1:8890/health" ].each do |url|
      error = assert_raises(ArgumentError) do
        ApplicationRecord.transaction { Outbound.request("memory.embeddings", url, payload_class: "none") }
      end
      assert_match "inside a transaction", error.message
    end

    assert_not_requested :any, /.*/
    assert_empty EgressEntry.all
    ActiveRecord.after_all_transactions_commit { Outbound.request("memory.embeddings", EMBEDDINGS, payload_class: "none") }
    assert_equal 1, EgressEntry.count
  end

  test "lets a loopback call through as local with memory none and every door off, and lists it" do
    MemorySetup.create!(mode: "none")
    sent = stub_request(:get, "http://127.0.0.1:8890/health").to_return(status: 200)

    Outbound.request("memory.embeddings", "http://127.0.0.1:8890/health", payload_class: "none")

    assert_requested sent
    assert_equal [ [ "memory.embeddings", "127.0.0.1", "local", true, 0, "none" ] ], register
  end

  test "keeps the memory server on this machine in every memory mode, with every consent" do
    setup = MemorySetup.create!(mode: "none", consents: MemorySetup::SLOTS.index_with { CONSENT })
    local = stub_request(:get, "http://127.0.0.1:8890/health")
    stub_request(:any, /forno-demo/)

    MemorySetup::MODES.each do |mode|
      setup.update!(mode:)

      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none")
      error = assert_raises(Outbound::Refused, mode) do
        Outbound.request("memory.server", "https://memoria.forno-demo.com/v1/default/banks/brain/memories/recall", method: :post,
          body: "fermento", payload_class: "owner_text")
      end
      assert_equal :purpose_off, error.reason, mode
    end

    assert_requested local, times: MemorySetup::MODES.size
    assert_not_requested :any, /forno-demo/
    assert_equal [ [ "memory.server", "127.0.0.1", "local", true, 0, "none" ],
      [ "memory.server", "memoria.forno-demo.com", "remote", false, 0, "owner_text" ] ] * MemorySetup::MODES.size, register
  end

  # P5-14: the one server that is not Brain's he said yes to, at the very address, and nothing else.
  test "lets the memory server's calls out only to the address he said yes to, while memory is there" do
    there = { "at" => CONSENT, "url" => "https://memoria.forno-demo.example/h", "bank" => "brain-0123456789ab", "here" => { "mode" => "embed" } }
    setup = MemorySetup.create!(mode: "embed", consents: { "server" => there })
    stub_request(:any, /forno-demo/)
    ask = ->(url, purpose = "memory.server") { Outbound.request(purpose, url, payload_class: "none") }

    assert_equal "200", ask.("https://memoria.forno-demo.example/h/health").code
    [ "https://memoria.forno-demo.example/health", "https://memoria.forno-demo.example:8443/h/health", "http://memoria.forno-demo.example/h/health", "https://outra.forno-demo.example/h/health" ].each do |url|
      assert_raises(Outbound::Refused, url) { ask.(url) }
    end
    [ "https://memoria.forno-demo.example/h/health", "http://127.0.0.1:8899/health" ].each { |url| assert_raises(Outbound::Refused, "no test is at work") { ask.(url, "memory.server_test") } }
    setup.update!(mode: "none")
    assert_raises(Outbound::Refused) { ask.("https://memoria.forno-demo.example/h/health") }
  end

  test "lists a call that fails on the way out" do
    open_memory
    stub_request(:get, "https://api.forno-demo.com/v1/models").to_timeout

    assert_raises(Net::OpenTimeout) { Outbound.request("memory.models_catalog", "https://api.forno-demo.com/v1/models", payload_class: "metadata") }

    assert_equal [ [ "memory.models_catalog", "api.forno-demo.com", "remote", true, 0, "metadata" ] ], register
  end

  test "sends each verb it knows" do
    open_memory

    Outbound::METHODS.each_key do |method|
      sent = stub_request(method, "https://api.forno-demo.com/v1/x")
      Outbound.request("memory.llm", "https://api.forno-demo.com/v1/x", method:, payload_class: "none")
      assert_requested sent
    end
    assert_equal Outbound::METHODS.size, EgressEntry.allowed.count
  end

  test "refuses an unknown purpose, verb or URL, and a payload class off the list, writing and sending nothing" do
    open_memory
    stub_request(:any, /.*/)

    [
      [ "door.google", "https://www.googleapis.com/calendar", {} ], [ "door.drive", "https://www.googleapis.com/drive", {} ], [ "memória", "https://api.forno-demo.com", {} ],
      [ "memory.llm", "https://api.forno-demo.com", { method: :trace } ], [ "memory.llm", "ftp://api.forno-demo.com", {} ],
      [ "memory.llm", "https://voce:x@#{"api.forno-demo.com"}", {} ], [ "memory.llm", "file:///etc/hosts", {} ], [ "memory.llm", "/v1/chat", {} ], [ "memory.llm", "https:///v1", {} ]
    ].each do |purpose, url, options|
      assert_raises(ArgumentError, url) { Outbound.request(purpose, url, payload_class: "none", **options) }
    end
    assert_raises(ActiveRecord::RecordInvalid) { Outbound.request("memory.llm", "https://api.forno-demo.com", payload_class: "vault") }

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "takes nothing that says who asks along with a redirect to another host, port or scheme, and keeps it on the same one" do
    key = { "Authorization" => "Bearer chave-demo", "Cookie" => "a=b", "X-Api-Key" => "chave-demo", "User-Agent" => "Brain/3", "Accept" => "text/plain" }
    feed = "https://localhost:8899/a"
    [ [ "/b", true ], [ "https://LOCALHOST:8899/b", true ], [ "https://localhost:8898/b", false ], [ "https://127.0.0.1:8899/b", false ], [ "http://localhost:8899/b", false ] ].each do |target, kept|
      WebMock.reset!
      stub_request(:get, feed).to_return(status: 302, headers: { "Location" => target })
      got = nil
      stub_request(:get, URI.join(feed, target).to_s).to_return { |request| got = request.headers and { status: 200 } }

      Outbound.get("memory.embeddings", feed, payload_class: "none", headers: key)
      assert_equal [ "Brain/3", "text/plain" ], got.values_at("User-Agent", "Accept"), target
      assert_equal (kept ? [ "Bearer chave-demo", "a=b", "chave-demo" ] : [ nil, nil, nil ]), got.values_at("Authorization", "Cookie", "X-Api-Key"), target
    end
  end

  test "refuses a redirect to what is no web address as any such address, asking nobody" do
    %w[ ftp://forno-demo.com/a file:///etc/hosts ].each do |target|
      stub_request(:get, "http://127.0.0.1:8899/a").to_return(status: 302, headers: { "Location" => target })
      assert_raises(ArgumentError, target) { Outbound.get("memory.embeddings", "http://127.0.0.1:8899/a", payload_class: "none") }
    end
  end

  # Net::HTTP's own error repeats the whole header, and an error ends in a log.
  test "refuses a header of more than one line without saying what is in it, sending and listing nothing" do
    stub_request(:any, /.*/)

    [ { "Authorization" => "Bearer chave-demo\nX: 1" }, { "Authorization" => "Bearer chave-demo\r" }, { "X-chave-demo\n" => "1" } ].each do |headers|
      error = assert_raises(ArgumentError) { Outbound.request("memory.embeddings", "http://127.0.0.1:8890/a", payload_class: "none", headers:) }
      assert_no_match(/chave-demo/, error.message)
    end
    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "decides and lists the same for every presence, recording no event" do
    sent = stub_request(:get, "http://localhost:1234/v1/models")

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        acting_as(who) do
          assert_raises(Outbound::Refused, who.to_s) { Outbound.request("memory.llm", "https://api.openai.com/v1", payload_class: "none") }
          Outbound.request("memory.models_catalog", "http://localhost:1234/v1/models", payload_class: "none")
        end
      end
    end

    assert_requested sent, times: PRESENCE_CASES.size
    assert_equal [ [ false, "remote" ], [ true, "local" ] ] * PRESENCE_CASES.size, EgressEntry.order(:id).pluck(:allowed, :classification)
  end

  test "bounds a call by its timeout, connecting and reading, and by thirty seconds when it names none" do
    stub_request(:get, "http://127.0.0.1:8890/health")

    timeouts = capturing_http_timeouts do
      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none")
      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none", timeout: 0.7)
      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none", timeout: 12)
      Outbound.get("memory.server", "http://127.0.0.1:8890/health", payload_class: "none", timeout: 1.5)
    end

    assert_equal [ { open_timeout: 5, read_timeout: 30, write_timeout: 30 }, { open_timeout: 0.7, read_timeout: 0.7, write_timeout: 0.7 },
      { open_timeout: 5, read_timeout: 12, write_timeout: 12 }, { open_timeout: 1.5, read_timeout: 1.5, write_timeout: 1.5 } ], timeouts
  end

  test "refuses a timeout that is not a positive number of seconds, sending and listing nothing" do
    stub_request(:any, /.*/)

    [ 0, -1, Float::INFINITY, Float::NAN, "2", nil ].each do |timeout|
      assert_raises(ArgumentError, timeout.inspect) { Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none", timeout:) }
    end

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "lists a call made inside a read that writes nothing else" do
    stub_request(:get, "http://127.0.0.1:8890/health")

    ActiveRecord::Base.while_preventing_writes do
      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none")
      assert_raises(ActiveRecord::ReadOnlyError) { Credential.create!(key: "memory.llm", value: "chave-demo") }
    end

    assert_equal [ [ "memory.server", "127.0.0.1", "local", true, 0, "none" ] ], register
    assert_not Credential.exists?(key: "memory.llm")
  end

  private
    # Every slot that takes a custom endpoint open toward the bakery's own provider, as the owner chose. The decider
    # takes none: its providers are the catalog's own (P5-08).
    def open_memory
      slots = MemorySetup::Catalog.slots.select { MemorySetup::Catalog.vendor(it, MemorySetup::Catalog::CUSTOM) }
      MemorySetup.create!(mode: "full", providers: slots.index_with { "custom" }, models: { "default" => "modelo-demo" },
        base_urls: slots.index_with { "https://api.forno-demo.com/v1" }, slot_models: (slots - %w[ llm ]).index_with { "modelo-demo" },
        consents: MemorySetup::SLOTS.index_with { CONSENT })
    end

    def register
      EgressEntry.order(:id).pluck(:purpose, :host, :classification, :allowed, :bytes_out, :payload_class)
    end
end
