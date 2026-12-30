require "support/phone_door"

# A program with Tailscale's name that answers as its documentation and its source say the real one does, and that nothing but this file
# made: the suite never runs the real one, which `Tailscale::Program` cannot find in the test environment. It lives in a folder of the
# test's, keeps what it serves in a file there, and writes down each call.
module FakeTailscale
  extend ActiveSupport::Concern
  include DiskFixtures, PhoneDoor

  # Built from its parts: the public name of a computer is never written whole here.
  NET = [ "rede-demo", "ts", "net" ].join(".")
  NAME = "padaria-demo.#{NET}"
  URL = "https://#{NAME}:8840"
  DOOR = "http://127.0.0.1:8840"
  CLOSED = "failed to connect to local Tailscale service; is Tailscale running?"
  REFUSED = "Access denied: serve config denied\n\nUse 'sudo tailscale serve --bg'.\nTo not require root, use 'sudo tailscale set --operator=$USER' once."
  # Of his network, and nobody else's business.
  STRANGERS = %w[ marina-demo celular-da-sonia-demo sonia-demo@padaria.example fd00::7 ].freeze
  # What else his computer serves.
  HIS = { "TCP" => { "443" => { "HTTPS" => true }, "8444" => { "TCPForward" => "127.0.0.1:5432" } },
    "Web" => { "#{NAME}:443" => { "Handlers" => { "/" => { "Proxy" => "http://127.0.0.1:8123" }, "/fotos" => { "Path" => "/srv/fotos" } } } },
    "Services" => { "svc:forno-demo" => { "TCP" => { "443" => { "HTTPS" => true } } } } }.freeze

  SOURCE = <<~'RUBY'
    require "json"
    here = File.dirname(File.realpath($PROGRAM_NAME))
    file = File.join(here, "state.json")
    world = JSON.parse(File.read(file))
    File.open(File.join(here, "calls"), "a") { |calls| calls.puts JSON.generate("words" => ARGV, "env" => ENV.keys.sort) }
    ends = world["newline"] || "\n"
    say = ->(data) { $stdout.binmode.write(JSON.pretty_generate(data).gsub("\n", ends) + ends) }
    fail_with = ->(text) { $stderr.write(text.gsub("\n", ends) + ends); exit 1 }

    how = world["how"].to_h
    how = how[ARGV.first(2).join(" ")] || how[ARGV.last] || how["*"]
    case how && how["does"]
    when "hang" then spawn("sleep", "60"); sleep 60
    when "flood" then $stdout.write("x" * how["bytes"]); exit
    when "bytes" then $stdout.binmode.write([ how["hex"] ].pack("H*")); exit
    when "text" then puts how["text"]; exit
    when "fail" then fail_with.(how["text"])
    when "leave" then spawn("sleep", "60"); nil
    end

    name = world.dig("status", "Self", "DNSName").to_s.chomp(".")
    serve = world["serve"]
    case ARGV
    in [ "status", "--json", "--peers=false" ] then say.(world["status"])
    in [ "status", "--json" ] then say.(world["status"].merge("Peer" => world["peers"]))
    in [ "serve", "status", "--json" ] then say.(serve)
    in [ "serve", "--bg", "--yes", /\A--https=(\d+)\z/ => port, target ]
      port = port[/\d+/]
      serve ||= {}
      if world["status"]["CertDomains"].to_a.empty?
        puts "\nServe is not enabled on your tailnet.\nTo enable, visit:\n\n         https://login.tailscale.example/f/serve"
        exit
      end
      fail_with.("error: netMap is nil") if name.empty?
      fail_with.("error: cannot serve web; already serving TCP") if serve.dig("TCP", port, "TCPForward")
      (serve["TCP"] ||= {})[port] = { "HTTPS" => true }
      ((serve["Web"] ||= {})["#{name}:#{port}"] ||= { "Handlers" => {} })["Handlers"]["/"] = { "Proxy" => target }
      File.write(file, JSON.generate(world.merge("serve" => serve)))
      puts "Available within your tailnet:", "", "https://#{name}:#{port}/", "|-- proxy #{target}", "", "Serve started and running in the background."
    in [ "serve", /\A--https=\d+\z/ => port, *path, "off" ]
      port = port[/\d+/]
      site = serve.to_h.dig("Web", "#{name}:#{port}")
      fail_with.("error: failed to remove web serve: handler does not exist") unless site
      path.empty? ? site["Handlers"].clear : site["Handlers"].delete(path[0].delete_prefix("--set-path=")) if path.size < 2
      if site["Handlers"].empty?
        serve["Web"].delete("#{name}:#{port}")
        serve["TCP"].delete(port)
        serve.fetch("AllowFunnel", {}).delete("#{name}:#{port}")
        %w[ Web TCP AllowFunnel ].each { |key| serve.delete(key) if serve[key] && serve[key].empty? }
      end
      File.write(file, JSON.generate(world.merge("serve" => serve)))
    end
  RUBY

  included do
    setup do
      @tailscale = Pathname(Dir.mktmpdir)
      program.write("#!#{RbConfig.ruby} --disable-gems\n#{SOURCE}")
      program.chmod(0o755)
      world "status" => status, "serve" => nil
      use_places program
      # The computer may be busy, and macOS looks at each new program before its first run.
      @patience, Tailscale::Program.patience = Tailscale::Program.patience, { look: 60, read: 60, write: 60 }
      @limit = Phone::Look::Asked::LIMIT
      waits_for_a_look 60
      acting_as(:owner) { Extension.turn_on("tailscale") }
    end

    teardown do
      Tailscale::Program.places = {}
      Tailscale::Program.patience = @patience
      waits_for_a_look @limit
      Brain::PhonePort.computer = nil
      FileUtils.rm_rf(@tailscale)
    end
  end

  # As if on another system, for every thread: Brain asks a `look` in one of its own (Platform.as is of one thread).
  def on_system(kind)
    before = Brain::Platform.instance_variable_get(:@current)
    Brain::Platform.instance_variable_set(:@current, Brain::Platform.new(kind))
    Phone::Look::Asked.clear
    yield
  ensure
    Brain::Platform.instance_variable_set(:@current, before)
  end

  # How long the Core waits for a `look`, which the fake program needs more of on a computer that runs the suite.
  def waits_for_a_look(seconds) = silence_warnings { Phone::Look::Asked.const_set(:LIMIT, seconds) }

  def program = @tailscale.join("tailscale")
  def use_places(*places)
    Phone::Look::Asked.clear
    Tailscale::Program.places = Brain::Platform::KINDS.index_with { places.map(&:to_s) }
  end

  # What `status --json --peers=false` answers, as its source writes it, with keys Brain has no use for.
  def status(state = "Running", name: NAME, https: true, ends: nil, **more)
    { "Version" => "1.98.2-t0", "TUN" => true, "BackendState" => state, "HaveNodeKey" => state == "Running", "AuthURL" => "", "TailscaleIPs" => [ "fd00::7" ],
      "Self" => { "ID" => "n1", "HostName" => "padaria demo", "DNSName" => ("#{name}." if name).to_s, "OS" => "macOS", "Online" => true, "UserID" => 7, "KeyExpiry" => ends&.utc&.iso8601 }.compact,
      "Health" => [], "MagicDNSSuffix" => NET, "CurrentTailnet" => { "Name" => STRANGERS[2], "MagicDNSSuffix" => NET, "MagicDNSEnabled" => true },
      "CertDomains" => (https ? [ name ] : nil), "User" => { "7" => { "LoginName" => STRANGERS[2], "DisplayName" => STRANGERS[0] } } }.merge(more.transform_keys(&:to_s))
  end

  def world(changes = nil)
    file = @tailscale.join("state.json")
    Phone::Look::Asked.clear
    now = file.exist? ? JSON.parse(file.read) : { "peers" => { "k" => { "HostName" => STRANGERS[1] } } }
    file.write(JSON.generate(now.merge!(changes.deep_stringify_keys))) if changes
    now
  end

  def served = world["serve"]
  # Makes its next calls do something else: all of them, or those whose first two words, or whose last, are `when_asked`.
  def behaves(does, when_asked: "*", **values) = world("how" => { when_asked => { does:, **values } })
  def behaves_well = world("how" => nil)

  def calls = @tailscale.join("calls").then { it.exist? ? it.readlines.map { |line| JSON.parse(line) } : [] }
  def words = calls.map { it["words"] }
  def writes = words.reject { it.include?("status") }

  def accept_and_turn_on = in_person { Phone::Way.turn_on("tailscale", accepted: world.dig("status", "Self", "DNSName").chomp(".")) }
  def look = Phone::Look.of("tailscale")
  def problem(key, part = :title) = I18n.t("tailscale.problems.#{key}.#{part}")
end
