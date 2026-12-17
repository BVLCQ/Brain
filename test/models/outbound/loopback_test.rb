require "test_helper"

# Whether a loopback port is taken (P5-01): a listener on any address makes it taken, IPv4 or IPv6, which TCPServer's
# SO_REUSEADDR would hide on macOS.
class Outbound::LoopbackTest < ActiveSupport::TestCase
  test "reads a port taken by a program listening on 127.0.0.1, 0.0.0.0, ::1 or ::, and free once it lets go" do
    [ "127.0.0.1", "0.0.0.0", "::1", "::" ].each do |address|
      server = begin
        TCPServer.new(address, 0)
      rescue Errno::EADDRNOTAVAIL, Errno::EAFNOSUPPORT
        next # this machine has no IPv6
      end
      port = server.addr[1]

      assert_not Outbound::Loopback.port_free?(port), "a listener on #{address} takes the port"
      server.close
      assert Outbound::Loopback.port_free?(port), "free again once #{address} lets go"
    end
  end

  test "leaves the port free after asking" do
    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    server.close

    2.times { assert Outbound::Loopback.port_free?(port) }
  end
end
