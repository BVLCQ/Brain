require "test_helper"
require "support/other_memory_server"
require "socket"

# What a proxy of the environment hears of the calls to a memory server that is not Brain's (P5-14), on real sockets: of a plain `http` one
# nothing, as it would read all of it, the key too; of an `https` one the host and the port. WebMock is off, and the only addresses are this
# computer's and one of a private range that leads nowhere.
class Outbound::ProxyTest < ActiveSupport::TestCase
  KEY = OtherMemoryServer::KEY
  # Of `fc00::/7`, a network of somebody's own, which this computer is on none of.
  NOWHERE = "http://[fdb7:5c1e:9a40:#{SecureRandom.hex(2)}::1]:8899".freeze
  VARIABLES = %w[ http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY ].freeze

  setup do
    @environment = ENV.to_h.slice(*VARIABLES)
    VARIABLES.each { ENV.delete(it) }
    @heard = Queue.new
    @proxy = TCPServer.new("127.0.0.1", 0)
    @thread = Thread.new { loop { answer(@proxy.accept) } }
    %w[ http_proxy https_proxy ].each { ENV[it] = "http://127.0.0.1:#{@proxy.addr[1]}" }
    WebMock.disable!
  end

  teardown do
    WebMock.enable!
    @thread.kill
    @proxy.close
    VARIABLES.each { ENV.delete(it) }
    ENV.update(@environment)
  end

  test "hears nothing of a server of his network over plain http" do
    assert_not_nil URI(NOWHERE).find_proxy, "a call that asks the environment would go by it"

    # Refused or with no way to it, by where the test runs; what matters is who heard.
    assert_raises(*Outbound::NETWORK_ERRORS) { send_to(NOWHERE) }
    assert_empty heard
  end

  test "hears the host and the port of one over https, and no more" do
    assert_raises(*Outbound::NETWORK_ERRORS) { send_to(OtherMemoryServer::THERE) }

    assert_equal [ "CONNECT memoria.forno-demo.example:443 HTTP/1.1" ], heard.map { it.lines.first.chomp }
    assert_no_match(/#{KEY}|fermento|memories/, heard.join)
  end

  private
    def send_to(address)
      MemorySetup.delete_all
      MemorySetup.create!(mode: "embed", consents: { "server" => { "at" => Time.current.iso8601, "url" => address, "bank" => "brain-0123456789ab", "here" => { "mode" => "embed" } } })
      Outbound.request("memory.server", "#{address}/v1/default/banks/brain-0123456789ab/memories", method: :post, body: "fermento", payload_class: "owner_text", bearer: -> { KEY }, timeout: 1)
    end

    # A call is heard before it is answered, so all of them are here by now.
    def heard = @heard_all ||= [].tap { |all| all << @heard.pop until @heard.empty? }

    def answer(socket)
      text = +""
      while (line = socket.gets) && line != "\r\n"
        text << line
      end
      @heard << text
      socket.write "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
    ensure
      socket.close
    end
end
