require "test_helper"
require "support/free_ports"

# The phone's port (ADR-0035 item 2) with a real Puma, started the way `rails server` starts it with this checkout's
# config/puma.rb, and a client that writes its bytes by hand: which listener accepted a request is the socket's to say.
class Brain::PhonePortTest < ActiveSupport::TestCase
  include FreePorts

  # Answers which door took the request, and how long a body reached the app.
  SERVER = <<~RUBY.freeze
    Process.setrlimit(:NOFILE, Integer(ENV["BRAIN_TEST_FILES"])) if ENV["BRAIN_TEST_FILES"]
    require "rackup"
    require "rack/handler/puma"
    boot = rand(1 << 60)
    app = lambda do |env|
      next [ 200, {}, [ boot.to_s ] ] if env["PATH_INFO"] == "/boot"
      said = [ Brain::PhonePort.accepted?(env) ? "phone" : "computer", env["rack.input"].read.bytesize, Brain::PhonePort.number.inspect ].join(" ")
      [ 200, { "content-type" => "text/plain", "content-length" => said.bytesize.to_s }, [ said ] ]
    end
    Rackup::Handler.get("puma").run(app, Port: Integer(ENV.fetch("PORT")), Host: "127.0.0.1", user_supplied_options: %i[ Port Host ])
  RUBY

  # The heaviest body the computer's port takes: 1 GB of files, and 1 MB of the form round them (config/puma.rb).
  COMPUTER_LIMIT = 1.gigabyte + 1.megabyte

  test "tells the phone's requests by the listener that took them, whatever the client writes" do
    with_puma do |main, phone|
      assert_equal "computer 0 #{phone}", ask(main, "GET / HTTP/1.1", "Host: localhost:#{main}")

      [ "Host: localhost:#{main}", "Host: 127.0.0.1:#{main}", "Host: x\r\nX-Forwarded-Host: localhost:#{main}\r\nX-Forwarded-Port: #{main}",
        "Host: localhost:#{main}\r\nPuma.Socket: x\r\nServer-Port: #{main}" ].each do |headers|
        assert_equal "phone 0 #{phone}", ask(phone, "GET / HTTP/1.1", headers), headers
      end
      assert_equal "phone 0 #{phone}", ask(phone, "GET http://localhost:#{main}/ HTTP/1.1", "Host: localhost:#{main}")
      assert_match(/\A400/, status(phone, "GET / HTTP/1.1", "Host: x\r\nHost: localhost:#{main}"), "Puma itself takes no second Host")
      assert_equal "computer 0 #{phone}", ask(main, "GET / HTTP/1.1", "Host: padaria-demo.rede.example\r\nX-Forwarded-Port: #{phone}")
    end
  end

  test "takes a small body at the phone's port, with a length or in chunks, and any at the computer's" do
    limit = Brain::PhonePort::BODY_LIMIT
    with_puma do |main, phone|
      assert_equal "phone #{limit} #{phone}", ask(phone, "POST / HTTP/1.1", "Host: x\r\nContent-Length: #{limit}", "a" * limit)
      assert_match(/\A413/, status(phone, "POST / HTTP/1.1", "Host: x\r\nContent-Length: #{limit + 1}"))
      assert_match(/\A413/, status(phone, "POST / HTTP/1.1", "Host: x\r\nTransfer-Encoding: chunked", "#{(limit + 1).to_s(16)}\r\n#{"a" * (limit + 1)}"))
      assert_equal "computer #{limit + 1} #{phone}", ask(main, "POST / HTTP/1.1", "Host: x\r\nContent-Length: #{limit + 1}", "a" * (limit + 1))
      assert_match(/\A413/, status(main, "POST / HTTP/1.1", "Host: x\r\nContent-Length: #{COMPUTER_LIMIT + 1}"), "but one that could fill the disk")
      # Puma waits for the bytes of a length it takes, and answers nothing to a client that ends without them.
      assert_empty exchange(main, "POST / HTTP/1.1", "Host: x\r\nContent-Length: #{COMPUTER_LIMIT}", ends: true)
    end
  end

  test "a body the phone's side never finishes sending holds none of the threads" do
    with_puma do |main, phone|
      slow = Array.new(6) { TCPSocket.new("127.0.0.1", phone).tap { |it| it.write("POST / HTTP/1.1\r\nHost: x\r\nContent-Length: 100\r\n\r\na") } }

      assert_equal "computer 0 #{phone}", Timeout.timeout(30) { ask(main, "GET / HTTP/1.1", "Host: x") }
    ensure
      slow&.each(&:close)
    end
  end

  test "takes the next number when the first has a listener, one on every address included, and none is left when all do" do
    first = free_run
    held = [ TCPServer.new("0.0.0.0", first), TCPServer.new("127.0.0.1", first + 1) ]
    with_puma(first:) { |_main, phone| assert_equal first + 2, phone }

    held += (first + 2...first + Brain::PhonePort::CANDIDATES).map { TCPServer.new("127.0.0.1", it) }
    with_puma(first:) do |main, phone|
      assert_nil phone
      assert_equal "computer 0 nil", ask(main, "GET / HTTP/1.1", "Host: x"), "Brain runs without it"
    end
  ensure
    held&.each(&:close)
  end

  test "never takes Brain's own port, which nobody listens on yet when it looks" do
    first = free_run
    with_puma(first:, main: first) do |main, phone|
      assert_equal first + 1, phone
      assert_equal "computer 0 #{phone}", ask(main, "GET / HTTP/1.1", "Host: x")
    end
  end

  test "looks for its number apart from every port Brain gives anything else on the computer" do
    ours = Brain::PhonePort.candidates(Brain::Constants::PHONE_PORT).to_a
    installer = Rails.root.join("script/install").read
    brains = Range.new(*%w[ FIRST LAST ].map { Integer(installer[/^#{it}_PORT=(\d+)$/, 1]) }).to_a
    memory = [ Memory::Runtime::INSTALLED, Memory::Runtime::DEVELOPMENT ].flat_map { it.ports.to_a + (it.decider_port...it.decider_port + Memory::Runtime::Mlx::PORT_SPAN).to_a }
    others = File.readlines(Rails.root.join("AGENTS.md")).grep(/\A  \| \d{4}/).grep_v(/owner's phone/).flat_map { it.split("|")[1].scan(/\d{4}/).map(&:to_i) }

    assert_equal Brain::PhonePort::CANDIDATES, ours.size
    assert_includes brains, Brain::Constants::INSTALLED_PORT
    assert_operator others.size, :>=, 6
    assert_empty ours & (brains + memory + others + Memory::Runtime::Compose::RESERVED_PORTS + Brain::Demo::Supervisor::PORTS.to_a)
  end

  test "starts without it when the number it was told is no port, and never looks past the last there is" do
    [ "abc", "0", "-1", "70000", "88 40", "8840x" ].each { |said| assert_nil Brain::PhonePort.first({ "BRAIN_PHONE_PORT" => said }), said }
    assert_equal [ 8840, 9000 ], [ {}, { "BRAIN_PHONE_PORT" => "9000" } ].map { Brain::PhonePort.first(it) }
    assert_equal 65_530..65_535, Brain::PhonePort.candidates(65_530)

    with_puma(BRAIN_PHONE_PORT: "abc") { |main, phone| assert_equal [ nil, "computer 0 nil" ], [ phone, ask(main, "GET / HTTP/1.1", "Host: x") ] }
  end

  # The preview on the owner's delivery platform: a container that is told its PORT, publishes that one, and has the preview switch.
  test "opens nothing beside the port a container is told, with the preview's switch" do
    with_puma(BRAIN_PREVIEW: "1") { |main, phone| assert_equal [ nil, "computer 0 nil" ], [ phone, ask(main, "GET / HTTP/1.1", "Host: x") ] }
  end

  test "goes without a number the system refuses, whatever the reason" do
    real = TCPServer.method(:new)
    [ Errno::EACCES, Errno::EADDRNOTAVAIL, Errno::EADDRINUSE ].each do |refusal|
      TCPServer.define_singleton_method(:new) { |*| raise refusal }
      assert_nil Brain::PhonePort.listen(first: 9000), refusal.name
    end
  ensure
    TCPServer.define_singleton_method(:new, real)
  end

  test "holds few connections open at the phone's port, so the computer's pages keep their files, and the rest wait their turn" do
    with_puma(BRAIN_TEST_FILES: "96") do |main, phone|
      idle = Array.new(120) { TCPSocket.new("127.0.0.1", phone).tap { it.write("GET / HTTP/1.1\r\nHost: x\r\n") } }
      3.times { assert_equal "computer 0 #{phone}", Timeout.timeout(20) { ask(main, "GET / HTTP/1.1", "Host: x") } }

      idle.last.write("Connection: close\r\n\r\n")
      assert_nil idle.last.wait_readable(1), "all the places are taken"
      idle.first(100).each(&:close)
      assert_match(/phone 0 #{phone}\z/, Timeout.timeout(20) { idle.last.read })
    ensure
      idle&.each(&:close)
    end
  end

  test "keeps its number through a restart in place" do
    with_puma do |main, phone, pid|
      before = ask(main, "GET /boot HTTP/1.1", "Host: x")
      Process.kill("USR2", pid)
      assert wait_for { (ask(main, "GET /boot HTTP/1.1", "Host: x") rescue nil).presence&.then { it != before } }
      assert_equal "phone 0 #{phone}", ask(phone, "GET / HTTP/1.1", "Host: x")
      assert_equal "computer 0 #{phone}", ask(main, "GET / HTTP/1.1", "Host: x")
    end
  end

  test "is wanted by an installed Brain, and by no demo, preview or plain checkout" do
    installed = { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => "/tmp/dados" }

    assert Brain::PhonePort.wanted?(installed)
    assert Brain::PhonePort.wanted?({ "BRAIN_PHONE_PORT" => "8840" })
    [ {}, { "RAILS_ENV" => "production" }, installed.merge("BRAIN_DEMO" => "1"), installed.merge("BRAIN_PREVIEW" => "1"),
      { "BRAIN_PHONE_PORT" => "8840", "BRAIN_PREVIEW" => "1" } ].each { assert_not Brain::PhonePort.wanted?(it), it.inspect }
  end

  test "refuses, as a phone's, a request whose socket can no longer say who took it" do
    gone = Object.new.tap { |it| it.define_singleton_method(:to_io) { raise Errno::EINVAL } }
    assert_not Brain::PhonePort.accepted?({ "puma.socket" => gone }), "with no phone's port there is no phone"

    Brain::PhonePort.number = 8840
    assert Brain::PhonePort.accepted?({ "puma.socket" => gone })
  ensure
    Brain::PhonePort.number = nil
  end

  private
    def with_puma(first: free_run, main: first + Brain::PhonePort::CANDIDATES, **also)
      Dir.mktmpdir do |dir|
        script = File.join(dir, "server.rb").tap { File.write(it, SERVER) }
        env = { "PORT" => main.to_s, "BRAIN_PHONE_PORT" => first.to_s, "RAILS_ENV" => "test", "PIDFILE" => File.join(dir, "pid"), "BRAIN_DATA_DIR" => nil,
          "BRAIN_DEMO" => nil, "BRAIN_PREVIEW" => nil, "SOLID_QUEUE_IN_PUMA" => nil }.merge(also.transform_keys(&:to_s))
        log = File.join(dir, "log")
        pid = Process.spawn(env, RbConfig.ruby, "-rbundler/setup", script, chdir: Rails.root.to_s, out: log, err: log)
        said = wait_for { Process.wait(pid, Process::WNOHANG) ? break : (ask(main, "GET / HTTP/1.1", "Host: x") rescue nil) } or flunk File.read(log)
        yield main, said.split.last.then { it == "nil" ? nil : Integer(it) }, pid
      ensure
        Process.kill("KILL", pid) && Process.wait(pid) if pid
      end
    end

    def ask(port, line, headers, body = "") = exchange(port, line, headers, body).split("\r\n\r\n", 2).last

    def status(...) = exchange(...).delete_prefix("HTTP/1.1 ")

    def exchange(port, line, headers, body = "", ends: false)
      socket = TCPSocket.new("127.0.0.1", port)
      socket.write("#{line}\r\n#{headers}\r\nConnection: close\r\n\r\n#{body}")
      socket.close_write if ends
      socket.read
    ensure
      socket&.close
    end

    def wait_for
      deadline = 60.seconds.from_now
      until (found = yield) || Time.current > deadline
        sleep 0.1
      end
      found
    end
end
