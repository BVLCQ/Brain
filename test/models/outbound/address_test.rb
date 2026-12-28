require "test_helper"

# Where the name of an extension's host leads (P7-03b, R4): the internet's own addresses, and no other network's behind a public name.
class Outbound::AddressTest < ActiveSupport::TestCase
  V4 = ->(*octets) { octets.join(".") }

  test "takes an address of the internet, in either version" do
    [ V4[93, 184, 216, 34], V4[8, 8, 8, 8], V4[172, 15, 255, 255], V4[172, 32, 0, 0], V4[100, 63, 255, 255], V4[100, 128, 0, 0], V4[223, 255, 255, 255], V4[192, 167, 255, 255],
      "2606:4700::1111", "2a00:1450:4001:82b::200e", "::ffff:#{V4[93, 184, 216, 34]}", "64:ff9b::#{V4[93, 184, 216, 34]}" ].each { assert Outbound::Address.public?(it), it }
  end

  test "takes none of this machine's, of a private network's, or of one that is nobody's, however it is written" do
    [ V4[0, 0, 0, 0], V4[10, 0, 0, 1], V4[100, 64, 0, 1], V4[100, 127, 255, 255], V4[127, 0, 0, 1], V4[127, 255, 0, 1], V4[169, 254, 169, 254], V4[172, 16, 0, 1], V4[172, 31, 255, 255],
      V4[192, 0, 0, 170], V4[192, 0, 2, 1], V4[192, 88, 99, 1], V4[192, 168, 0, 20], V4[198, 18, 0, 1], V4[198, 19, 255, 255], V4[198, 51, 100, 1], V4[203, 0, 113, 1], V4[224, 0, 0, 1],
      V4[240, 0, 0, 1], V4[255, 255, 255, 255], "::", "::1", "::#{V4[127, 0, 0, 1]}", "::ffff:#{V4[192, 168, 0, 20]}", "::ffff:#{V4[127, 0, 0, 1]}", "64:ff9b::#{V4[10, 0, 0, 1]}",
      "64:ff9b:1::1", "fe80::1", "fe80::1%en0", "fc00::1", "fd12:3456::1", "fec0::1", "ff02::1", "100::1", "2001::1", "2001:db8::1", "2002:c0a8:14::1", "3fff::1", "4000::1", "", "pão" ]
      .each { assert_not Outbound::Address.public?(it), it }
  end

  test "gives the address to connect to, IPv4 first, and none when a single one of the name's is not public" do
    sixth = "2606:4700::1111"
    { [ sixth, HostNames::PUBLIC ] => HostNames::PUBLIC, sixth => sixth, [ HostNames::PUBLIC, HostNames::PRIVATE ] => nil, [ HostNames::PUBLIC, "::1" ] => nil, HostNames::PRIVATE => nil, [] => nil }.each do |leads, address|
      HostNames.leads = { "api.forno-demo.example" => leads }
      if address.nil? then assert_nil Outbound::Address.public_of("api.forno-demo.example", timeout: 1), leads.inspect
      else assert_equal address, Outbound::Address.public_of("api.forno-demo.example", timeout: 1), leads.inspect
      end
    end
  end
end
