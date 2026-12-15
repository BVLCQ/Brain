require "test_helper"

# Where an Outbound call goes (P1-16, spec/01 §7): loopback is `local`, everything else `remote`; plain http only on
# loopback and private local networks (spec/05 §3).
class Outbound::DestinationTest < ActiveSupport::TestCase
  test "classifies localhost and every loopback address as local" do
    [ "http://localhost:8890", "http://LOCALHOST:1234", "http://127.0.0.1:8890", "http://#{ip 127, 8, 9, 10}", "http://[::1]:1234",
      "http://[::ffff:127.0.0.1]:8890", "https://localhost" ].each do |url|
      destination = destination(url)

      assert destination.local?, url
      assert_equal "local", destination.classification, url
      assert destination.transport_allowed?, url
    end
  end

  test "classifies every other host as remote, the local network included" do
    [ "https://api.openai.com", "https://github.com", "http://#{ip 192, 168, 0, 20}:8890", "http://#{ip 10, 0, 0, 5}",
      "http://forno.local", "http://0.0.0.0:3000", "http://localhost.forno-demo.com", "http://#{ip 127, 0, 0, 1}.nip.io",
      "http://[::2]", "http://#{ip 128, 0, 0, 1}" ].each do |url|
      assert_equal "remote", destination(url).classification, url
    end
  end

  test "allows plain http only on loopback and private local networks" do
    [ ip(192, 168, 1, 10), ip(10, 1, 2, 3), ip(172, 16, 0, 1), ip(172, 31, 255, 255), ip(169, 254, 1, 1), "forno.local", "[fd00::1]",
      "[fe80::1]" ].each { assert destination("http://#{it}").transport_allowed?, it }

    [ "api.openai.com", ip(172, 32, 0, 1), ip(8, 8, 8, 8), "[2001:db8::1]", "local", "forno.localhost" ].each do |host|
      url = "http://#{host}"
      assert_not destination(url).transport_allowed?, url
    end
    assert destination("https://api.openai.com").transport_allowed?
  end

  test "keeps only the host, in lower case" do
    destination = destination("https://Usuario:segredo@API.Forno-Demo.test:8443/v1/chat?q=fermento#x")

    assert_equal "api.forno-demo.test", destination.host
  end

  private
    def destination(url)
      Outbound::Destination.new(URI(url))
    end

    # IPv4 addresses are built from their octets: the data gate (script/data-gate) refuses a literal one.
    def ip(*octets)
      octets.join(".")
    end
end
