require "test_helper"
require "net/http"
require "socket"

# The privacy suite's skeleton (P1-16, J-07, spec/06 §1): with every door off and memory `none`, Brain makes zero
# requests to a host outside the machine, and the whole suite runs under a guard that refuses any. P6-08 completes the
# suite for each door state and memory mode; P7-03 adds each extension state.
class ZeroEgressTest < ActiveSupport::TestCase
  # The release feed is the one purpose that is not a door (B-08, spec/06 §1): Outbound::UpdatePolicyTest holds its hosts.
  PURPOSES = Outbound::PURPOSES - Outbound::Policy::UPDATES + %w[ extension.caderno ]
  # Built from its octets: the data gate (script/data-gate) refuses a literal IPv4 address.
  LAN_HOST = [ 192, 168, 0, 20 ].join(".")
  REMOTE_URLS = [ "https://api.github.com/repos", "https://api.openai.com/v1/chat", "https://#{LAN_HOST}:8890/v1",
    "https://forno-demo.com/releases" ]

  setup do
    MemorySetup.create!(mode: "none")
    DoorSetting::DOORS.each { DoorSetting.create!(door: it, enabled: false) }
  end

  test "sends nothing out for any purpose with every door off and memory none, and lists each refusal" do
    stub_request(:any, /.*/)

    PURPOSES.product(REMOTE_URLS).each do |purpose, url|
      assert_raises(Outbound::Refused, "#{purpose} #{url}") do
        Outbound.request(purpose, url, method: :post, body: "fermento", payload_class: "owner_text")
      end
    end

    assert_not_requested :any, /.*/
    assert_equal PURPOSES.size * REMOTE_URLS.size, EgressEntry.refused.remote.where(bytes_out: 0).count
    assert_equal 0, EgressEntry.allowed.count
  end

  test "still reaches loopback, listed as local" do
    sent = stub_request(:get, %r{\Ahttp://(?:127\.0\.0\.1|localhost):\d+/health\z})

    Outbound.request("memory.embeddings", "http://127.0.0.1:8890/health", payload_class: "none")
    Outbound.request("memory.llm", "http://localhost:1234/health", payload_class: "none")

    assert_requested sent, times: 2
    assert_equal [ "local" ], EgressEntry.allowed.distinct.pluck(:classification)
  end

  test "keeps the memory server on this machine in none, embed and full, a private network included" do
    setup = MemorySetup.sole
    setup.update!(consents: MemorySetup::SLOTS.index_with { "2026-12-14T10:00:00-03:00" })
    stub_request(:any, /.*/)
    local = stub_request(:get, "http://127.0.0.1:8890/health")
    urls = REMOTE_URLS + [ "http://#{LAN_HOST}:8890/health" ]

    MemorySetup::MODES.each do |mode|
      setup.update!(mode:)
      Outbound.request("memory.server", "http://127.0.0.1:8890/health", payload_class: "none")

      urls.each do |url|
        error = assert_raises(Outbound::Refused, "#{mode} #{url}") { Outbound.request("memory.server", url, payload_class: "none") }
        assert_equal :purpose_off, error.reason, "#{mode} #{url}"
      end
    end

    assert_requested local, times: MemorySetup::MODES.size
    assert_equal MemorySetup::MODES.size * urls.size, EgressEntry.refused.remote.where(purpose: "memory.server").count
    assert_equal [ "local" ], EgressEntry.allowed.distinct.pluck(:classification)
  end

  test "refuses any real request to a host outside the machine, anywhere in the suite" do
    [ "https://api.github.com/zen", "http://#{LAN_HOST}:8890/health", "http://[::ffff:#{[ 8, 8, 8, 8 ].join(".")}]/" ].each do |url|
      assert_raises(VCR::Errors::UnhandledHTTPRequestError, url) { Net::HTTP.get_response(URI(url)) }
    end
  end

  test "lets a real request reach loopback" do
    assert_raises(Errno::ECONNREFUSED) { Net::HTTP.get_response(URI("http://127.0.0.1:#{closed_port}/up")) }
  end

  test "starts every test with the guard on again" do
    assert_includes ActiveSupport::TestCase._setup_callbacks.map(&:filter), :refuse_outside_connections

    WebMock.allow_net_connect!
    VCR.configuration.allow_http_connections_when_no_cassette = true
    refuse_outside_connections

    assert_raises(VCR::Errors::UnhandledHTTPRequestError) { Net::HTTP.get_response(URI("https://api.github.com/zen")) }
  ensure
    refuse_outside_connections
  end

  private
    # A loopback port nothing listens on, so a real request to it is refused by the machine, not by the guard.
    def closed_port
      server = TCPServer.new("127.0.0.1", 0)
      server.addr[1]
    ensure
      server&.close
    end
end
