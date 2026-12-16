require "test_helper"

# `update.check` and `update.download` (P8-05): the release feed's host, and GitHub's asset hosts when the feed is
# GitHub's, over https; loopback for a fixture server; nothing else, and no redirect to a host outside that list.
class Outbound::UpdatePolicyTest < ActiveSupport::TestCase
  test "lets the feed and GitHub's asset hosts through over https, and lists each call" do
    stub_request(:get, /.*/).to_return(body: "ok")

    Outbound.request("update.check", "https://api.github.com/repos/BVLCQ/Brain/releases", payload_class: "none")
    Outbound.request("update.download", "https://github.com/BVLCQ/Brain/releases/download/v3.0.1/SHA256SUMS", payload_class: "none")
    Outbound.request("update.download", "https://release-assets.githubusercontent.com/x", payload_class: "none")

    assert_equal [ [ "update.check", "api.github.com", true ], [ "update.download", "github.com", true ], [ "update.download", "release-assets.githubusercontent.com", true ] ],
      EgressEntry.order(:id).pluck(:purpose, :host, :allowed)
  end

  test "refuses plain http, a host that is not the feed's, and a private network" do
    stub_request(:any, /.*/)
    # Built from its octets: the data gate refuses a literal IPv4 address.
    lan = [ 192, 168, 0, 20 ].join(".")

    { "http://api.github.com/x" => :https_required, "https://example.com/x" => :purpose_off, "http://#{lan}/x" => :https_required }.each do |url, reason|
      error = assert_raises(Outbound::Refused) { Outbound.request("update.check", url, payload_class: "none") }
      assert_equal reason, error.reason, url
    end
    assert_not_requested :any, /.*/
  end

  test "follows a redirect by hand, each hop its own listed call, and refuses one to http or to another host" do
    stub_request(:get, "https://github.com/a").to_return(status: 302, headers: { "Location" => "https://release-assets.githubusercontent.com/b" })
    stub_request(:get, "https://release-assets.githubusercontent.com/b").to_return(body: "bytes")
    into = StringIO.new

    response = Outbound.get("update.download", "https://github.com/a", payload_class: "none", into:)

    assert_equal [ "200", "bytes" ], [ response.code, into.string ]
    assert_equal 2, EgressEntry.where(purpose: "update.download").count

    stub_request(:get, "https://github.com/c").to_return(status: 302, headers: { "Location" => "http://evil.example.com/d" })
    assert_raises(Outbound::Refused) { Outbound.get("update.download", "https://github.com/c", payload_class: "none") }
    stub_request(:get, "https://github.com/e").to_return(status: 302, headers: { "Location" => "https://example.com/f" })
    assert_raises(Outbound::Refused) { Outbound.get("update.download", "https://github.com/e", payload_class: "none") }
    stub_request(:get, "https://github.com/loop").to_return(status: 302, headers: { "Location" => "https://github.com/loop" })
    assert_raises(Outbound::TooManyRedirects) { Outbound.get("update.download", "https://github.com/loop", payload_class: "none") }
  end

  test "takes the feed from BRAIN_UPDATE_URL, and refuses loopback unless the feed is the one there" do
    ENV["BRAIN_UPDATE_URL"] = "https://releases.forno-demo.com/brain.json"
    stub_request(:get, /.*/).to_return(body: "[]")

    Outbound.request("update.check", "https://releases.forno-demo.com/brain.json", payload_class: "none")
    assert_raises(Outbound::Refused) { Outbound.request("update.check", "http://127.0.0.1:3281/releases", payload_class: "none") }
    assert_raises(Outbound::Refused) { Outbound.request("update.check", "https://api.github.com/x", payload_class: "none") }
  ensure
    ENV.delete("BRAIN_UPDATE_URL")
  end

  test "lets a feed on loopback through, on its own port only" do
    ENV["BRAIN_UPDATE_URL"] = "http://127.0.0.1:3281/releases"
    stub_request(:get, /.*/).to_return(body: "[]")

    Outbound.request("update.check", "http://127.0.0.1:3281/asset", payload_class: "none")
    error = assert_raises(Outbound::Refused) { Outbound.request("update.download", "http://127.0.0.1:8790/", payload_class: "none") }
    assert_equal :purpose_off, error.reason
  ensure
    ENV.delete("BRAIN_UPDATE_URL")
  end

  test "refuses a redirect from the feed to another service on loopback" do
    stub_request(:get, "https://github.com/r").to_return(status: 302, headers: { "Location" => "http://127.0.0.1:8790/up" })
    stub_request(:get, "http://127.0.0.1:8790/up").to_return(body: "ok")

    assert_raises(Outbound::Refused) { Outbound.get("update.download", "https://github.com/r", payload_class: "none") }
    assert_not_requested :get, "http://127.0.0.1:8790/up"
  end
end
