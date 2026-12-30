require "test_helper"
require "support/fake_tailscale"

# The way by Tailscale (P8-17, ADR-0035 items 14 and 15): how it stands in each state, and one address of the computer's, its own, turned on
# and off, with all else he serves left as it was.
class Tailscale::PhoneWayTest < ActiveSupport::TestCase
  include FakeTailscale

  STATES = { "NeedsLogin" => :signed_out, "NeedsMachineAuth" => :unapproved, "Stopped" => :closed, "Starting" => :starting, "NoState" => :starting, "Dormindo" => :unread, nil => :unread, 7 => :unread }.freeze

  test "each state has its words, what to do, and the button that leads there" do
    STATES.each do |state, key|
      world "status" => status(state)
      assert_problem key, "way", state.inspect
      assert_raises(Brain::Error::Validation, state.inspect) { accept_and_turn_on }
    end
    world "status" => status(https: false)
    assert_problem :https, "address"
    world "status" => status.merge("CertDomains" => [ "outra-demo.#{NET}" ])
    assert_problem :https, "address"
    world "status" => status(name: nil)
    assert_problem :https, "address"
    assert_empty writes
  end

  test "each variant says in its own way that it is closed" do
    { "the app of the App Store" => "The Tailscale GUI failed to start: failed to connect to local Tailscale service; is Tailscale running?", "Linux" => CLOSED,
      "the open one" => "failed to connect to local tailscaled; it doesn't appear to be running (sudo systemctl start tailscaled ?)", "Windows" => "#{CLOSED}\r\n" }.each do |variant, text|
      behaves "fail", text: text
      assert_problem :closed, "way", variant
    end
    behaves "fail", text: "unknown flag: --peers"
    assert_problem :unread, "way"
  end

  test "Windows' answers, with their line ends, are read, and its program is the one under WSL2" do
    world "newline" => "\r\n", "serve" => HIS
    Tailscale::Program.places = { "wsl2" => [ program.to_s ] }
    on_system("wsl2") do
      assert_equal URL, accept_and_turn_on.origin
      assert in_person { Phone::Way.turn_off }
    end
    on_system("linux") { assert_problem :missing, "way" }
  end

  test "asks for the name before it is public, and says once, before it is on, what to know of Tailscale" do
    assert_equal [ NAME, false, I18n.t("tailscale.said") ], [ look.accept.what, look.accepted?, look.said ]
    assert_equal [ nil, "https://tailscale.com/pricing" ], look.notices.map { it.open&.url }
    [ nil, "", "outra-demo.#{NET}" ].each { |name| assert_raises(Brain::Error::Validation) { in_person { Phone::Way.turn_on("tailscale", accepted: name) } } }
    assert_empty writes

    accept_and_turn_on
    assert look.accepted?
    assert_equal [ I18n.t("tailscale.notices.first_time") ], look.notices.map(&:text)
    assert_equal NAME, Event.last.particulars["accepted"]
  end

  test "turns on the port of Brain's door, by its address in numbers, with those words and no others" do
    assert_equal URL, accept_and_turn_on.origin
    assert_equal [ [ "serve", "--bg", "--yes", "--https=8840", DOOR ] ], writes
    assert_equal({ "TCP" => { "8840" => { "HTTPS" => true } }, "Web" => { "#{NAME}:8840" => { "Handlers" => { "/" => { "Proxy" => DOOR } } } } }, served)

    assert in_person { Phone::Way.turn_off }
    assert_equal [ "serve", "--https=8840", "off" ], writes.last
    assert_empty served
    assert_no_match(/\breset\b/, Rails.root.glob("extensions/tailscale/**/*").select(&:file?).map(&:read).join)
  end

  test "all else that he serves is the same, byte for byte, after on, off and on" do
    world "serve" => HIS
    before = JSON.generate(served)
    2.times do
      accept_and_turn_on
      his = served.deep_dup
      assert his["TCP"].delete("8840") && his["Web"].delete("#{NAME}:8840")
      assert_equal before, JSON.generate(his)
      assert in_person { Phone::Way.turn_off }
      assert_equal before, JSON.generate(served)
    end
  end

  test "goes to the next port when one is his, and says so when they all are" do
    world "serve" => { "TCP" => { "8840" => { "HTTPS" => true } }, "Web" => { "#{NAME}:8840" => { "Handlers" => { "/" => { "Proxy" => "http://127.0.0.1:3000" } } } },
      "Foreground" => { "s1" => { "TCP" => { "8841" => { "TCPForward" => "127.0.0.1:22" } } } } }
    assert_equal "https://#{NAME}:8842", accept_and_turn_on.origin
    in_person { Phone::Way.turn_off }

    all = { "TCP" => (8840..8849).to_h { [ it.to_s, { "HTTPS" => true } ] } }
    world "serve" => all
    assert_problem :taken, "address"
    assert_raises(Brain::Error::Validation) { accept_and_turn_on }
    assert_equal all, served
  end

  test "never uses a port that Funnel has, whatever Brain's own is" do
    [ 443, 8443, 10_000, 8440, 9_995, 65_530 ].each do |door|
      ports = Tailscale::Address.ports(door)
      assert_empty ports & [ 443, 8443, 10_000 ]
      assert ports.all? { it.between?(1, 65_535) } && ports.any?
    end
  end

  test "how it stands is asked with no owner and no write, and is a whole answer whatever comes" do
    worlds = [ { "status" => status }, { "status" => status(name: nil) }, { "status" => status("Dormindo") }, { "status" => {} }, { "status" => status, "serve" => 7 } ]
    accept_and_turn_on
    worlds.each do |changes|
      world changes
      said = Current.set(presence: "system") do
        ActiveRecord::Base.while_preventing_writes { Brain::Extensions.acting_as("tailscale") { assert_kind_of String, Tailscale::PhoneWay.title; assert_equal "Tailscale", Tailscale::PhoneWay.phone_program; Tailscale::PhoneWay.look(port: 8840) } }
      end
      assert_kind_of Hash, said, changes.inspect
      required = said[:problem] ? said[:problem].values_at(:title, :text, :step) : said[:accept].values_at(:title, :text, :what, :label)
      assert required.all?(&:present?), changes.inspect
    end
    assert_equal 1, writes.size, "the turning on alone"
  end

  test "Funnel on Brain's own address closes the door, and goes with the address" do
    accept_and_turn_on
    world "serve" => served.merge("AllowFunnel" => { "#{NAME}:8840" => true })
    Phone::WatchJob.perform_now
    assert_equal [ nil, [], {} ], [ Phone::Way.kept, Phone::Way.leaving, served ]
    assert_equal problem(:funnel), Event.last.particulars["why"]
  end

  test "without permission says so with the maker's instructions, asks for no password, and keeps nothing on" do
    behaves "fail", when_asked: DOOR, text: REFUSED
    refused = assert_raises(Phone::Way::Refused) { accept_and_turn_on }.look.problem
    assert_equal [ problem(:refused), "address", "https://tailscale.com/kb/1080/cli" ], [ refused.title, refused.step, refused.open.url ]
    assert_equal [ nil, [] ], [ Phone::Way.kept, Phone::Way.leaving ]
    assert_nil served
    assert_no_match(/sudo/, YAML.load_file(Rails.root.join("extensions/tailscale/config/locales/pt-BR.yml")).to_s)
  end

  test "a program that ends well and did nothing turned nothing on" do
    behaves "text", when_asked: DOOR, text: "Serve is not enabled on your tailnet."
    assert_equal problem(:unread), assert_raises(Phone::Way::Refused) { accept_and_turn_on }.look.problem.title
    assert_nil Phone::Way.open

    behaves_well
    accept_and_turn_on
    behaves "text", when_asked: "off", text: "pronto"
    assert_equal false, in_person { Phone::Way.turn_off }
    assert_equal [ nil, %w[ tailscale ] ], [ Phone::Way.kept, Phone::Way.leaving ]
  end

  test "signed out between the look and the press opens nothing" do
    look
    world "status" => status("NeedsLogin")
    assert_raises(Brain::Error::Validation) { in_person { Phone::Way.turn_on("tailscale", accepted: NAME) } }
    assert_equal problem(:signed_out), look.problem.title
    assert_empty writes
  end

  test "Funnel on a port of Brain's keeps the address off, however it is written, and on another thing of his does not" do
    Brain::PhonePort.computer = [ 8790 ]
    [ "http://127.0.0.1:8840", "http://localhost:8840/", "localhost:8790", "8790", "https+insecure://[::1]:8840/x", "http://localhost.:8840", "http://127.1:8840", "http://#{0x7f000001}:8840", "http://0x7f000001:8840",
      "http://[::ffff:127.0.0.1]:8840", "http://[::]:8840", "http://[::ffff:0.0.0.0]:8840", "http://voce@127.0.0.1:8840", "http://voce:x@localhost:8840", ":8840?x", "http://127.0.0.1:8840?x", "http://127.0.0.1:8840#x", "http://forno-demo.localhost:8840", "http://localhost.localdomain:8840", "http://a b:8840", "?" ].each do |target|
      world "serve" => funnel("Proxy" => target)
      assert_problem :funnel, "way", target
      assert look.problem.closes
    end
    world "serve" => { "TCP" => { "443" => { "TCPForward" => "127.0.0.1:8840", "TerminateTLS" => NAME } }, "AllowFunnel" => { "#{NAME}:443" => true } }
    assert_problem :funnel, "way"
    world "serve" => { "Foreground" => { "s1" => funnel("Proxy" => "http://127.0.0.1:8840") } }
    assert_problem :funnel, "way"
    accept = funnel("Proxy" => "http://127.0.0.1:8840").slice("AllowFunnel")
    world "serve" => funnel("Proxy" => "http://127.0.0.1:8840").except("AllowFunnel").merge("Foreground" => { "s1" => accept })
    assert_problem :funnel, "way", "opened in one part and served in another"

    [ funnel("Proxy" => "http://127.0.0.1:8123"), funnel("Proxy" => "http://forno-demo.local:8840"), funnel("Proxy" => "http://forno-demo:8840"), funnel("Proxy" => "http://[fd00::7]:8840"), funnel("Proxy" => "http://localhost"), funnel("Proxy" => "http://127.0.0.1/8840"),
      funnel("Proxy" => "http://127.0.0.1:88400"), funnel("Proxy" => "unix:/tmp/8840"), funnel("Path" => "/srv/8840"), funnel("Proxy" => DOOR).merge("AllowFunnel" => { "#{NAME}:443" => false }) ].each do |his|
      world "serve" => his
      assert_nil look.problem, his.inspect
    end
  end

  test "a list of what is served that is not of the shape it knows is not nothing" do
    [ { "TCP" => [] }, { "Web" => "x" }, { "Web" => { "#{NAME}:443" => { "Handlers" => [ 1 ] } } }, { "AllowFunnel" => [ "#{NAME}:443" ] }, { "Foreground" => { "s" => 1 } }, [], 7 ].each do |said|
      world "serve" => said
      assert_problem :unread, "way", said.inspect
    end
  end

  test "Funnel turned on after closes the door at the next look, with Saúde red and the reason in History" do
    accept_and_turn_on
    world "serve" => served.deep_merge(funnel("Proxy" => DOOR))
    Phone::WatchJob.perform_now

    assert_nil Phone::Way.kept
    assert_nothing door("GET", "/celular", host: "#{NAME}:8840")
    event = Event.last
    assert_equal [ "extension_phone_way_closed", "system", problem(:funnel) ], [ event.action, event.presence, event.particulars["why"] ]
    assert_equal funnel("Proxy" => DOOR), served, "his Funnel is his to turn off"
    with_the_phones_port { assert_equal [ "erro", true ], Health::Checks.phone.then { [ it.level, it.cause.include?(problem(:funnel)) ] } }
  end

  test "a request that came through Funnel is refused at the door" do
    accept_and_turn_on
    assert_equal 200, door("GET", "/celular", host: "#{NAME}:8840").status
    assert_nothing door("GET", "/celular", host: "#{NAME}:8840", "HTTP_TAILSCALE_FUNNEL_REQUEST" => "?1")
  end

  test "a name that changed closes the door, leaves nothing that answers, and is asked about again" do
    accept_and_turn_on
    world "status" => status(name: "forno-demo.#{NET}")
    Phone::WatchJob.perform_now

    assert_equal [ nil, [] ], [ Phone::Way.kept, Phone::Way.leaving ]
    assert_equal problem(:renamed), Event.last.particulars["why"]
    assert_equal [ "forno-demo.#{NET}", false ], [ look.accept.what, look.accepted? ]
    assert_raises(Brain::Error::Validation) { in_person { Phone::Way.turn_on("tailscale") } }
    assert_equal "https://forno-demo.#{NET}:8841", accept_and_turn_on.origin
  end

  test "off with Tailscale stopped closes the door at once, says that the address stays, and takes it when it can" do
    accept_and_turn_on
    behaves "fail", text: CLOSED
    assert_equal false, in_person { Phone::Way.turn_off }
    assert_nothing door("GET", "/celular", host: "#{NAME}:8840")
    Phone::WatchJob.perform_now
    assert_equal %w[ tailscale ], Phone::Way.leaving

    behaves_well
    Phone::WatchJob.perform_now
    assert_equal [ [], {} ], [ Phone::Way.leaving, served ]
    assert_equal 1, Event.where(action: "extension_phone_way_closed").count, "said once"
  end

  test "the extension off with Tailscale stopped, or gone, closes the door and remembers the address" do
    accept_and_turn_on
    use_places @tailscale.join("nada")
    acting_as(:owner) { Extension.find_by!(name: "tailscale").turn_off }
    assert_equal [ nil, %w[ tailscale ] ], [ Phone::Way.open, Phone::Way.leaving ]

    use_places program
    Phone::Way.settle
    assert_equal [ [], {} ], [ Phone::Way.leaving, served ]
  end

  test "a cut between the turning on and the record leaves nothing on after the next start, and one before it finds nothing" do
    accept_and_turn_on
    leaving = Phone::Way.path.dirname.join("phone-way-leaving-tailscale.json")
    File.write(leaving, { extension: "tailscale", address: nil, door: 8840 }.to_json)
    Phone::Way.path.delete
    world "serve" => HIS.deep_merge(served).deep_merge("TCP" => { "8900" => { "HTTPS" => true } }, "Web" => { "#{NAME}:8900" => { "Handlers" => { "/" => { "Proxy" => DOOR } } } })
    Phone::Way.settle
    assert_equal [ %w[ 443 8444 8900 ], [] ], [ served["TCP"].keys.sort, Phone::Way.leaving ], "one that he made by hand, outside Brain's ports, is his"

    File.write(leaving, { extension: "tailscale", address: nil, door: 8840 }.to_json)
    assert_no_changes(-> { served }) { Phone::Way.settle }
    assert_empty Phone::Way.leaving
  end

  test "takes back only what still leads to Brain's door, and leaves what he put beside it" do
    accept_and_turn_on
    beside = served.deep_dup
    beside["Web"]["#{NAME}:8840"]["Handlers"]["/fotos"] = { "Proxy" => "http://127.0.0.1:8123" }
    world "serve" => beside
    assert in_person { Phone::Way.turn_off }
    assert_equal [ "serve", "--https=8840", "--set-path=/", "off" ], writes.last
    assert_equal [ "/fotos" ], served["Web"]["#{NAME}:8840"]["Handlers"].keys

    world "serve" => nil
    accept_and_turn_on
    his = { "TCP" => { "8840" => { "HTTPS" => true } }, "Web" => { "#{NAME}:8840" => { "Handlers" => { "/" => { "Proxy" => "http://127.0.0.1:3000" } } } } }
    world "serve" => his
    assert_problem :lost, "address"
    assert in_person { Phone::Way.turn_off }
    assert_equal his, served
  end

  test "a stop takes the address down and the start puts the same one up, with all else he serves left as it was" do
    world "serve" => HIS
    accept_and_turn_on
    on = served
    Phone::Way.rest
    assert_equal HIS, served
    assert_equal [ nil, NAME ], [ look.problem, look.accept.what ], "nothing is missing: it rests"
    Phone::Way.instance_variable_get(:@resting_lock).close

    world "status" => status("Stopped")
    Phone::Way.settle
    assert_equal [ HIS, true ], [ served, Phone::Way.resting.present? ]
    world "status" => status
    Phone::WatchJob.perform_now
    assert_equal [ on, URL ], [ served, Phone::Way.open.origin ]

    Phone::Way.rest
    Phone::Way.instance_variable_get(:@resting_lock).close
    his = { "TCP" => { "8840" => { "TCPForward" => "127.0.0.1:5432" } } }
    world "serve" => his
    Phone::Way.settle
    assert_equal [ nil, nil, his, problem(:taken) ], [ Phone::Way.open, Phone::Way.resting, served, Event.last.particulars["why"] ], "he gave the port to something else meanwhile"
  end

  test "Abrir o Tailscale opens its window where it has one, and leads to the maker's page where it has none" do
    opened = []
    before, Tailscale::Program.opener = Tailscale::Program.opener, ->(command, environment) { opened << [ command, environment ] }
    world "status" => status("NeedsLogin")
    assert_equal [ false, "https://tailscale.com/kb/1065/macos-variants" ], on_system("apple_silicon") { look.problem.open.then { [ it.program, it.url ] } }
    assert_equal "https://tailscale.com/kb/1031/install-linux", on_system("linux") { look.problem.open.url }
    assert_error_reported(Tailscale::Program::Failed) { assert_raises(Phone::Way::Failed, "it says nothing is opening") { press_open "tailscale" } }
    assert_empty opened

    inside = @tailscale.join("Tailscale.app/Contents/MacOS").tap(&:mkpath).join("Tailscale")
    FileUtils.cp(program, inside)
    FileUtils.cp(@tailscale.join("state.json"), inside.dirname)
    use_places inside
    assert_equal [ I18n.t("tailscale.open_window"), true, nil ], look.problem.open.then { [ it.label, it.program, it.url ] }
    press_open "tailscale"
    assert_equal [ "open", @tailscale.join("Tailscale.app").to_s ], opened.sole.first
    assert_not_includes opened.sole.last.keys, "TAILSCALE_BE_CLI"

    Tailscale::Program.new(Tailscale::Program::PLACES["wsl2"].sole).show
    assert_equal [ "explorer.exe", 'C:\Program Files\Tailscale\tailscale-ipn.exe' ], opened.last.first
    assert_equal "/mnt/c/Windows", opened.last.last["PATH"].split(":").last, "the login service's PATH has no folder of Windows"
    assert_raises(Tailscale::Program::Failed) { Tailscale::Program.new("/usr/bin/tailscale").show }
  ensure
    Tailscale::Program.opener = before
  end

  test "two Brains on one computer each have their address, and one never touches the other's" do
    accept_and_turn_on
    other = served.deep_dup
    other["TCP"]["8841"], other["Web"]["#{NAME}:8841"] = { "HTTPS" => true }, { "Handlers" => { "/" => { "Proxy" => "http://127.0.0.1:8841" } } }
    world "serve" => other
    assert in_person { Phone::Way.turn_off }
    assert_equal %w[ 8841 ], served["TCP"].keys
    accept_and_turn_on
    assert_equal %w[ 8840 8841 ], served["TCP"].keys.sort
  end

  test "warns from two weeks before the sign-in ends, on the page and on Saúde" do
    accept_and_turn_on
    assert_equal "ok", Tailscale::WayHealth.call.level
    { 15.days => 0, 13.days => 1, -1.day => 0 }.each do |ahead, said|
      world "status" => status(ends: ahead.from_now)
      day = ahead.from_now.in_time_zone(Current.zone).strftime("%d/%m/%Y")
      assert_equal said, look.notices.count { it.text.include?(day) }, ahead.inspect
      assert_equal said.zero? ? "ok" : "aviso", Tailscale::WayHealth.call.level
    end
  end

  test "Saúde says what stops the way that is on, and asks nothing of Tailscale while none is" do
    assert_equal [ "ok", I18n.t("tailscale.health.off") ], Tailscale::WayHealth.call.then { [ it.level, it.cause ] }
    assert_empty calls
    accept_and_turn_on
    world "status" => status("Stopped")
    assert_equal [ "aviso", true ], Tailscale::WayHealth.call.then { [ it.level, it.cause.include?(problem(:closed)) ] }
    world "status" => status, "serve" => served.deep_merge(funnel("Proxy" => DOOR))
    assert_equal "erro", Tailscale::WayHealth.call.level
    Brain::PhonePort.number = nil
    asked = calls.size
    assert_equal [ "ok", asked ], [ Tailscale::WayHealth.call.level, calls.size ], "a checkout and the demo have no port for a phone"
  end

  test "keeps, shows and logs nothing of the people and devices of his network" do
    log = StringIO.new
    before, Rails.logger = Rails.logger, Logger.new(log)
    accept_and_turn_on
    seen = [ look, Tailscale::Standing.new(Brain::Extensions.phone_way("tailscale")).computer, Tailscale::WayHealth.call ].map(&:inspect)
    behaves "fail", text: STRANGERS.join(" ")
    look
    in_person { Phone::Way.turn_off }

    kept = Dir[File.join(@data_dir, "**/*")].select { File.file?(it) }.map { File.read(it) }
    STRANGERS.each { |stranger| assert_not_includes [ *seen, *kept, log.string, *Event.last(5).map { it.attributes.to_s } ].join("\n"), stranger }
    assert words.none? { it.first == "status" && it.exclude?("--peers=false") }
  ensure
    Rails.logger = before
  end

  test "declares no host, and offers no command" do
    manifest = Brain::Extensions.registry.manifest("tailscale")
    assert_equal [ [], [], {} ], [ manifest.egress.to_a, manifest.outbound.to_a, manifest.doors.to_h ]
    assert_empty Brain::Extensions.registry.entries(:command).select { it.extension == "tailscale" }
  end

  private
    def assert_problem(key, step, message = nil)
      found = look.problem
      assert_equal [ problem(key), step ], [ found&.title, found&.step ], message
    end

    def funnel(handler) = { "TCP" => { "443" => { "HTTPS" => true } }, "Web" => { "#{NAME}:443" => { "Handlers" => { "/" => handler } } }, "AllowFunnel" => { "#{NAME}:443" => true } }

    def with_the_phones_port
      before, ENV["BRAIN_PHONE_PORT"] = ENV["BRAIN_PHONE_PORT"], "8840"
      yield
    ensure
      before ? ENV["BRAIN_PHONE_PORT"] = before : ENV.delete("BRAIN_PHONE_PORT")
    end
end
