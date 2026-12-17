require "test_helper"

# The extension bridge to Outbound (P5-02, spec/11 §4): an extension reaches a host only for a purpose its manifest
# declares in `outbound`, and only while it is on. Anything else is refused before Outbound is asked, so nothing is
# sent and nothing is listed; what the bridge lets through, Outbound judges and lists as for the Core.
class Brain::Extensions::RequestTest < ActiveSupport::TestCase
  include HttpTimeouts

  HEALTH = "http://127.0.0.1:8890/health"
  DECIDE = "https://inference.hindsight.vectorize.io/v1/systemone"
  DECIDER_KEY = "chave-decisor-demo-0003"
  CONSENT = "2026-12-14T10:00:00-03:00"

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    @registry.add(Brain::Extensions::Manifest.parse("name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "outbound" => [ "memory.server", "memory.decider" ]))
    @extension = Extension.create!(name: "caderno", version: "1.0.0", enabled: true)
  end

  teardown do
    Brain::Extensions.registry = @official
  end

  test "hands a declared purpose to Outbound, which sends it and lists it" do
    sent = stub_request(:post, HEALTH).with(body: "{}", headers: { "Content-Type" => "application/json" }).to_return(body: "{\"status\":\"healthy\"}")

    response = Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none", method: :post, body: "{}",
      headers: { "Content-Type" => "application/json" })

    assert_requested sent
    assert_equal [ "200", "{\"status\":\"healthy\"}" ], [ response.code, response.body ]
    assert_equal [ [ "memory.server", "127.0.0.1", "local", true, 2, "none" ] ], register
  end

  test "lets a declared purpose through from every presence, recording no event" do
    sent = stub_request(:get, HEALTH)

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        acting_as(who) { Brain::Extensions.request(:caderno, :"memory.server", HEALTH, payload_class: "none") }
      end
    end

    assert_requested sent, times: PRESENCE_CASES.size
  end

  test "refuses a purpose the manifest does not declare, or one Outbound does not know, sending and listing nothing" do
    stub_request(:any, /.*/)

    [ "memory.llm", "door.github", "extension.caderno", "memory.vault", "", nil ].each do |purpose|
      error = assert_raises(Brain::Extensions::Refused, purpose.inspect) do
        Brain::Extensions.request("caderno", purpose, HEALTH, payload_class: "none")
      end
      assert_equal :outbound_undeclared, error.reason
      assert_equal "outbound", error.details[:field]
    end

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "refuses an extension that is off, not installed or not loaded, sending and listing nothing" do
    stub_request(:any, /.*/)

    @extension.update!(enabled: false)
    assert_equal :extension_off, refusal_for("caderno")

    @extension.destroy!
    assert_equal :extension_off, refusal_for("caderno")

    Extension.create!(name: "fermento", version: "1.0.0", enabled: true)
    assert_equal :not_loaded, refusal_for("fermento")

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "leaves the policy to Outbound: a declared purpose to a remote host is refused there, and listed" do
    stub_request(:any, /.*/)

    error = assert_raises(Outbound::Refused) do
      Brain::Extensions.request("caderno", "memory.server", "https://memoria.forno-demo.com/health", payload_class: "none")
    end

    assert_equal :purpose_off, error.reason
    assert_not_requested :any, /.*/
    assert_equal [ [ "memory.server", "memoria.forno-demo.com", "remote", false, 0, "none" ] ], register
  end

  # A slot's key (P5-08, spec/11 R8): the extension names the slot, and the Core puts its Credential in the request's
  # Authorization header on the way out. The value never passes through the extension's hands, a URL or a log.
  test "puts the slot's key in the Authorization header, out of the extension's reach" do
    open_decider
    sent = stub_request(:post, DECIDE).with(headers: { "Authorization" => "Bearer #{DECIDER_KEY}" }).to_return(body: "{}")
    headers = { "Content-Type" => "application/json", "authorization" => "Bearer forjada" }.freeze

    response = Brain::Extensions.request("caderno", "memory.decider", DECIDE, payload_class: "owner_text", method: :post, body: "{}",
      headers:, secret: "decider")

    assert_requested sent
    assert_not_requested :post, DECIDE, headers: { "Authorization" => "Bearer forjada" }
    assert_equal "Bearer forjada", headers["authorization"], "the caller's headers stay as they were"
    assert_not_includes [ response.body, response.to_hash ].to_s, DECIDER_KEY
    assert_not_includes EgressEntry.sole.attributes.values.join(" "), DECIDER_KEY
    assert_equal [ [ "memory.decider", "inference.hindsight.vectorize.io", "remote", true, 2, "owner_text" ] ], register
  end

  test "refuses another slot's key, one for another host, or one never given, sending and listing nothing" do
    open_decider
    stub_request(:any, /.*/)

    { [ "memory.decider", "llm" ] => :secret_foreign, [ "memory.server", "decider" ] => :secret_foreign,
      [ "memory.decider", "github" ] => :secret_foreign }.each do |(purpose, slot), reason|
      error = assert_raises(Brain::Extensions::Refused, slot) { Brain::Extensions.request("caderno", purpose, DECIDE, payload_class: "none", secret: slot) }
      assert_equal [ reason, "secret" ], [ error.reason, error.details[:field] ]
    end

    # Only to the chosen provider, over https: never to this machine, where any listener would read the key.
    [ "http://127.0.0.1:8000/v1/systemone", "https://localhost/v1/systemone", "https://api.typesafe.ai/v1/systemone",
      "http://inference.hindsight.vectorize.io/v1/systemone", "https:///v1" ].each do |url|
      error = assert_raises(Brain::Extensions::Refused, url) { Brain::Extensions.request("caderno", "memory.decider", url, payload_class: "none", secret: "decider") }
      assert_equal :secret_host, error.reason, url
    end

    Credential.find_by!(key: "memory.decider").destroy!
    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions.request("caderno", "memory.decider", DECIDE, payload_class: "none", secret: "decider") }
    assert_equal :secret_missing, error.reason

    assert_not_requested :any, /.*/
    assert_equal 0, EgressEntry.count
  end

  test "bounds a call by its timeout, and inside a deadline by the time left, whichever is shorter" do
    stub_request(:get, HEALTH)

    timeouts = capturing_http_timeouts do
      Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none")
      Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none", timeout: 3)
      Brain::Extensions.deadline(0.8) do
        Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none")
        Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none", timeout: 0.2)
        Brain::Extensions.deadline(5) { Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none") }
      end
    end

    assert_equal [ 30, 3 ], timeouts.first(2).map { it[:read_timeout] }
    assert_operator timeouts[2][:read_timeout], :<=, 0.8
    assert_equal 0.2, timeouts[3][:read_timeout]
    assert_operator timeouts[4][:read_timeout], :<=, 0.8, "an inner deadline never outlasts the outer one"
  end

  test "refuses a call once its deadline passed, sending and listing nothing, and puts the outer deadline back" do
    stub_request(:get, HEALTH)

    Brain::Extensions.deadline(10) do
      travel_monotonic = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline] = travel_monotonic - 1
      assert_raises(Brain::Extensions::DeadlinePassed) { Brain::Extensions.request("caderno", "memory.server", HEALTH, payload_class: "none") }
    end
    assert_nil ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline]
    assert_kind_of Timeout::Error, Brain::Extensions::DeadlinePassed.new

    assert_not_requested :get, HEALTH
    assert_equal 0, EgressEntry.count

    [ 0, -1, Float::INFINITY, "1" ].each { |seconds| assert_raises(ArgumentError) { Brain::Extensions.deadline(seconds) { } } }
    Brain::Extensions.deadline(3) do
      assert_raises(ArgumentError) { Brain::Extensions.deadline(-1) { } }
      assert_not_nil ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline], "a refused inner deadline leaves the outer one"
    end
  end

  private
    def open_decider
      MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => CONSENT })
      Credential.create!(key: "memory.decider", value: DECIDER_KEY)
    end

    def refusal_for(name)
      assert_raises(Brain::Extensions::Refused) { Brain::Extensions.request(name, "memory.server", HEALTH, payload_class: "none") }.reason
    end

    def register
      EgressEntry.order(:id).pluck(:purpose, :host, :classification, :allowed, :bytes_out, :payload_class)
    end
end
