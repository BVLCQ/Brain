require "test_helper"

# The extension bridge to Outbound (P5-02, spec/11 §4): an extension reaches a host only for a purpose its manifest
# declares in `outbound`, and only while it is on. Anything else is refused before Outbound is asked, so nothing is
# sent and nothing is listed; what the bridge lets through, Outbound judges and lists as for the Core.
class Brain::Extensions::RequestTest < ActiveSupport::TestCase
  HEALTH = "http://127.0.0.1:8890/health"

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    @registry.add(Brain::Extensions::Manifest.parse("name" => "caderno", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "outbound" => [ "memory.server" ]))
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

  private
    def refusal_for(name)
      assert_raises(Brain::Extensions::Refused) { Brain::Extensions.request(name, "memory.server", HEALTH, payload_class: "none") }.reason
    end

    def register
      EgressEntry.order(:id).pluck(:purpose, :host, :classification, :allowed, :bytes_out, :payload_class)
    end
end
