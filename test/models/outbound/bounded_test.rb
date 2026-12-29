require "test_helper"
require "openssl"

# What `limit` and `deadline` hold of a call (P7-06b): all of the exchange, whatever the answer, over real connections to servers of this
# test on this machine. WebMock is off here, since it reads an answer whole before handing it over.
class Outbound::BoundedTest < ActiveSupport::TestCase
  LARGE = 64.megabytes
  # What a machine may hold on its own of what was sent and not read.
  HELD = 16.megabytes

  setup { WebMock.disable! }
  teardown { WebMock.enable! }

  test "answers an error with its code and headers, reading none of its body, however large or slow" do
    served(->(to) { to << "HTTP/1.1 404 Not Found\r\nX-Demo: forno\r\n\r\n"; pour(to, "x" * 1.megabyte) }) do |url, sent|
      response, into = call(url, limit: 1.kilobyte)
      assert_equal [ "404", "forno", "" ], [ response.code, response["x-demo"], into.string ]
      assert_operator sent.call, :<, HELD
    end
    served(->(to) { to << "HTTP/1.1 404 Not Found\r\n\r\n"; drip(to, "x") }) do |url|
      assert_equal "404", quickly { call(url, deadline: 5).first.code }
      assert_equal "404", quickly { call(url, limit: 10).first.code }
    end
  end

  test "stops at lines with no end, before a body, inside it and after it" do
    headers = "X-Demo: #{"y" * 1_000}\r\n"
    { "headers" => [ "HTTP/1.1 200 OK\r\n", headers ], "an error's headers" => [ "HTTP/1.1 404 Not Found\r\n", headers ], "one header" => [ "HTTP/1.1 200 OK\r\nX-Demo: ", "y" * 1_000 ],
      "answers before the answer" => [ "", "HTTP/1.1 100 Continue\r\n\r\n" ], "the size of a piece" => [ "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\noi\r\n5;", "y" * 1_000 ],
      "what follows the body" => [ "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\noi\r\n0\r\n", headers ] }.each do |where, (first, again)|
      served(->(to) { to << first; pour(to, again) }) do |url, sent|
        assert_raises(Outbound::TooLarge, where) { call(url, limit: 1.kilobyte) }
        assert_raises(Outbound::TooLarge, where) { call(url, deadline: 20) }
        assert_operator sent.call, :<, 2 * HELD, where
      end
    end
  end

  test "stops at the deadline wherever the answer trickles, though no wait reaches the timeout" do
    { "a header" => [ "HTTP/1.1 200 OK\r\nX-Demo: ", "y" ], "headers" => [ "HTTP/1.1 200 OK\r\n", "X: y\r\n" ], "a body" => [ "HTTP/1.1 200 OK\r\n\r\n", "x" ], "nothing yet" => [ "", "" ] }.each do |where, (first, again)|
      served(->(to) { to << first; drip(to, again) }) do |url|
        quickly { assert_raises(Outbound::Overdue, where) { call(url, deadline: 0.5) } }
      end
    end
  end

  test "stops at the deadline in a handshake that never comes, and calls nobody once it passed" do
    served(->(to) { drip(to, "") }, scheme: "https") { |url| quickly { assert_raises(Outbound::Overdue) { call(url, deadline: 0.5) } } }
    served(->(to) { to << "HTTP/1.1 200 OK\r\n\r\noi" }) do |url, _, calls|
      assert_raises(Outbound::Overdue) { call(url, deadline: -1) }
      assert_equal 0, calls.call
    end
  end

  test "stops at the deadline while a given name is still asked for, and lists the call as one that did not leave" do
    asked = Outbound::Address.method(:public_of)
    Outbound::Address.define_singleton_method(:public_of) { |*, **| sleep 5 }
    Current.set(presence: "owner", via: "ui") { quickly { assert_raises(Outbound::Overdue) { call("https://git.forno-demo.com/a", purpose: "extensions.repository", deadline: 0.5) } } }
    assert_not EgressEntry.last.allowed
  ensure
    Outbound::Address.define_singleton_method(:public_of, asked)
  end

  test "gives a good answer whole, in one piece or many, and follows a redirect without reading its body" do
    pieces = "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n#{"1\r\no\r\n" * 40_000}0\r\n\r\n"
    served(->(to) { to << pieces }) { |url| assert_equal "o" * 40_000, call(url, limit: 40_000, deadline: 20).last.string, "the lines between two pieces are counted anew at each" }
    served(->(to) { to << "HTTP/1.1 200 OK\r\nContent-Length: 2\r\n\r\noi" }) do |home|
      served(->(to) { to << "HTTP/1.1 302 Found\r\nLocation: #{home}\r\n\r\n"; pour(to, "x" * 1.megabyte) }) do |url, sent|
        into = StringIO.new(+"")
        assert_equal "200", Outbound.get("memory.server", url, payload_class: "none", into:, limit: 10).code
        assert_equal "oi", into.string
        assert_operator sent.call, :<, HELD
      end
    end
  end

  test "changes nothing for a call that gives neither, and takes neither without an IO" do
    long = "X-Demo: #{"y" * 1_000}\r\n" * 100
    served(->(to) { to << "HTTP/1.1 404 Not Found\r\n#{long}Content-Length: 5\r\n\r\nforno" }) do |url|
      assert_equal [ "404", "forno" ], Outbound.request("memory.server", url, payload_class: "none").then { [ it.code, it.body ] }
      assert_equal [ "404", "forno" ], call(url).first.then { [ it.code, it.body ] }
      [ { limit: 1 }, { deadline: 1 } ].each { |bound| assert_raises(ArgumentError) { Outbound.request("memory.server", url, payload_class: "none", **bound) } }
    end
  end

  private
    def call(url, purpose: "memory.server", deadline: nil, **bounds)
      into = StringIO.new(+"")
      deadline &&= Process.clock_gettime(Process::CLOCK_MONOTONIC) + deadline
      [ Outbound.request(purpose, url, payload_class: "none", into:, deadline:, **bounds), into ]
    end

    def quickly
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      yield.tap { assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 3 }
    end

    # A server that answers each connection by `answer`, its url, how many bytes it managed to send, and how many calls came.
    def served(answer, scheme: "http")
      server, calls = TCPServer.new("127.0.0.1", 0), 0
      @sent = 0
      thread = Thread.new do
        loop do
          client = server.accept
          calls += 1
          client.gets("\r\n\r\n") unless scheme == "https"
          answer.call(client)
        rescue Errno::EPIPE, Errno::ECONNRESET, Errno::EPROTOTYPE
          next
        ensure
          client&.close
        end
      end
      yield "#{scheme}://127.0.0.1:#{server.addr[1]}/x", -> { @sent }, -> { calls }
    ensure
      thread&.kill
      server&.close
    end

    def pour(to, piece)
      (LARGE / piece.bytesize).times { @sent += to.write(piece) }
    end

    def drip(to, piece)
      50.times { to.write(piece) && sleep(0.1) }
    end
end
