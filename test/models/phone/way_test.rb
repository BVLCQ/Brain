require "test_helper"
require "support/phone_door"

# The address the phone reaches this Brain by (ADR-0035 items 1 and 11): one at a time, his alone to turn on, and closed first
# whatever the extension does.
class Phone::WayTest < ActiveSupport::TestCase
  include DiskFixtures, NativeFixtures, PhoneDoor

  test "asks the extension for the address, with the phone's port, and keeps it in a file of his alone" do
    way = open_way

    assert_equal [ [ :on, PORT ] ], Batches::PhoneWay.calls
    assert_equal [ "batches", HOST, 443, ORIGIN, HOST ], [ way.extension, way.host, way.port, way.origin, way.authority ]
    assert_equal way.origin, Phone::Way.open.origin
    assert_equal 0o600, Phone::Way.path.stat.mode & 0o777
    event = Event.last
    assert_equal [ "extension_phone_way_opened", "owner", { "extension" => "batches", "address" => ORIGIN } ], [ event.action, event.presence, event.particulars ]
  end

  test "is his act in person: no agent, relaying him or not, no phone, no unattended run and no extension turns it on" do
    [ { presence: "agent" }, { presence: "agent", quote: "liga o celular" }, { presence: "unattended" }, { presence: "system" }, { presence: "owner", via: "phone" },
      { presence: "owner", actor_kind: "extension", actor_name: "batches" }, {} ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { Current.set(who) { Phone::Way.turn_on("batches") } }
    end
    assert_nil Phone::Way.open
    assert_empty Batches::PhoneWay.calls
  end

  test "one is on at a time: another closes the first, and takes its address back, before it opens" do
    open_way
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)
    in_person { Phone::Way.turn_on("caderno") }

    assert_equal "caderno", Phone::Way.open.extension
    assert_equal [ [ :on, PORT ], [ :off, true ] ], Batches::PhoneWay.calls
  end

  test "closes the door before it asks the extension, and stays closed when that fails" do
    open_way
    Batches::PhoneWay.failing = true

    assert_equal false, in_person { Phone::Way.turn_off }
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last, "the door was closed when it was asked"
    assert_nil Phone::Way.open
    assert_nothing door("GET", "/celular")
    assert_equal "extension_phone_way_closed", Event.last.action
  end

  test "undoing the turning on closes it" do
    open_way
    in_person { Event.find_by!(action: "extension_phone_way_opened").undo }

    assert_nil Phone::Way.kept
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
  end

  test "an extension that goes off closes its door with the switch, and does not open it when it comes back" do
    open_way
    Batches::PhoneWay.failing = true

    Extension.transaction do
      turn_off_test_extension
      assert_nil Phone::Way.open, "closed by the switch itself, before the address goes"
    end
    turn_on_test_extension
    assert_nil Phone::Way.open
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
  end

  test "opens nothing for an extension that failed, is off, has no way, or gave no address a phone can use" do
    Batches::PhoneWay.failing = true
    assert_error_reported(RuntimeError) { assert_raises(Phone::Way::Failed) { open_way } }
    Batches::PhoneWay.failing = false

    [ nil, "", "http://#{HOST}", "https://localhost:8443", "https://#{HOST}/x", "https://#{HOST}?x", "https://user@#{HOST}", "https://#{HOST}:99999", "https://#{HOST}\nx", "https://PADARIA.example",
      "https://#{HOST}:0", "https://a..example", "https://127.0.0.1 " ].each do |address|
      Batches::PhoneWay.address = address
      assert_raises(Brain::Error::Validation, address.inspect) { open_way }
      assert_equal :off, Batches::PhoneWay.calls.last.first
    end
    %w[ caderno processes nenhuma ].each { |name| assert_raises(Brain::Error::Validation) { in_person { Phone::Way.turn_on(name) } } }
    Brain::PhonePort.number = nil
    assert_raises(Brain::Error::Validation) { open_way }

    assert_nil Phone::Way.kept
    assert_empty Event.where(action: "extension_phone_way_opened")
  end

  # A native that did not load, developer mode off, the catalog, a removal, and a restore that cannot count on the record.
  test "goes with the extension however that one goes off or away, and never comes back with it" do
    {
      "a native that did not load" => ->(row) { row.fail_native("não carregou") },
      "a native switched off" => ->(row) { row.turn_off_native },
      "the catalog" => ->(row) { row.turn_off(removed: { "catalog" => "retirada" }) },
      "a restore, in the row alone" => ->(row) { Backup::Restore::Closing.send(:shut, "extension", row.name) },
      "a removal" => ->(row) { row.remove }
    }.each do |what, off|
      Extension.find_or_create_by!(name: "batches") { it.version = "1.0.0" }.update!(enabled: true)
      open_way
      Current.set(presence: "owner", via: "ui") { off.call(Extension.find_by!(name: "batches")) }

      assert_nil Phone::Way.kept, what
      assert_equal [ :off, true ], Batches::PhoneWay.calls.last, what
    end
  end

  # The roads of the row above as Brain walks them, with a phone that is in.
  test "a start that finds a crash mark closes the door before anything else runs, and the address goes once the code is back" do
    native_way_open
    secret, = authorized
    native_state.update { it["loading"] = "batches" }

    # The start after the crash: the code is left out, and its row is still on until the job that follows.
    Brain::NativeExtensions.boot
    all = Brain::Extensions.registry
    Brain::Extensions.registry = all.without("batches")
    assert Extension.find_by!(name: "batches").enabled
    assert_nothing door("GET", "/tarefas", cookie: secret)

    Extension::NativesJob.perform_now
    assert_equal [ false, I18n.t("native_extensions.reasons.crashed_loading") ], Extension.find_by!(name: "batches").then { [ it.enabled, it.last_error ] }
    assert_equal [ nil, %w[ batches ] ], [ Phone::Way.kept, Phone::Way.leaving ], "nobody to ask for the address yet"
    assert_equal "extension_phone_way_closed", Event.last.action

    Brain::Extensions.registry = all
    Phone::Way.settle
    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ]
    assert_nothing door("GET", "/tarefas", cookie: secret)
  end

  test "developer mode off, from any presence, closes the door of a native and takes its address back before its code goes" do
    native_way_open
    secret, = authorized

    acting_as(:unattended) { Preference.current.turn_off_developer_mode(prov: "observado", source: "SRC-0001") }

    assert_not Extension.find_by!(name: "batches").enabled
    assert_nil Brain::Extensions.registry.manifest("batches")
    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ]
    assert_nothing door("GET", "/tarefas", cookie: secret)
  end

  # No package of today's has code to give a way with: this one is made one, so that the switch is held to it before any does.
  test "the catalog's kill switch closes the door at its next look, with nobody there, and nothing opens it while the list names it" do
    Brain::Extensions.registry.packages["batches"] = Object.new
    @test_extension.update_columns(kind: "declarative")
    open_way
    secret, = authorized
    assert_equal 200, door("GET", "/tarefas", cookie: secret).status
    lists = "https://raw.githubusercontent.com/BVLCQ/brain-extensions"
    stub_request(:get, "#{lists}/main/removed.yaml").to_return(body: { "format" => 1, "removed" => [ { "name" => "batches", "reason" => "abria a porta a outros" } ] }.to_yaml)
    stub_request(:get, "#{lists}/index/index.json").to_return(body: { "format" => 1, "entries" => [] }.to_json)

    Extension::CatalogJob.perform_now

    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ]
    assert_nothing door("GET", "/tarefas", cookie: secret)
    assert_raises(Brain::Extensions::Refused) { in_person { @test_extension.reload.turn_on } }
    assert_raises(Brain::Error::Validation) { open_way }
  end

  test "a request that finds its extension gone, once the door was found open, does not come in" do
    open_way
    secret, = authorized
    assert_equal 200, door("GET", "/tarefas", cookie: secret).status
    just_after(Phone::Way, :open) { @test_extension.update_columns(enabled: false) }
    assert_nothing door("GET", "/tarefas", cookie: secret)
  end

  test "what goes with its extension is not in the way of undoing the switch" do
    open_way
    Current.set(presence: "owner", via: "ui", recorded_event_ids: []) do
      @test_extension.reload.turn_off
      assert_equal %w[ extension_disabled ], Event.where(id: Current.recorded_event_ids).pluck(:action)
    end
    assert_equal "extension_phone_way_closed", Event.last.action
  end

  # `Cut` is no StandardError, so nothing of Brain's handles it: what is on the disk is what a kill leaves.
  Cut = Class.new(Exception) # rubocop:disable Lint/InheritException

  test "cut anywhere while it turns on, the door is closed and the next start takes the address back" do
    cuts = {
      "asking" => [ Batches::PhoneWay.singleton_class, :turn_on ], "recording" => [ Extension, :phone_way_opened ], "opening" => [ Phone::Way.singleton_class, :path ]
    }
    cuts.each do |where, (owner, method)|
      # `path` is asked for by what is on already, before the wait and after it, by the closing, and by the opening last.
      calls = 0
      with_method(owner, method, ->(original, *args, **named) { (calls += 1) > (method == :path ? 3 : 0) ? raise(Cut) : original.call(*args, **named) }) do
        assert_raises(Cut, where) { open_way }
      end
      assert_nil Phone::Way.open, where
      assert_equal %w[ batches ], Phone::Way.leaving, where

      Phone::Way.settle
      assert_equal [ :off, true ], Batches::PhoneWay.calls.last, where
      assert_empty Phone::Way.leaving, where
      assert_equal Event.where(action: "extension_phone_way_opened").count, Event.where(action: "extension_phone_way_closed").count, where
    end
  end

  test "a disk or a database that refuses while it turns on leaves the door closed, and the address taken back" do
    full_disk = ->(_from, to) { to.to_s.end_with?(Phone::Way::FILE_NAME) ? raise(Errno::ENOSPC) : just_before(File, :rename, &full_disk) }
    just_before(File, :rename, &full_disk)
    assert_raises(Errno::ENOSPC) { open_way }
    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ]

    with_method(Extension, :phone_way_opened, ->(*) { raise ActiveRecord::StatementTimeout }) { assert_raises(ActiveRecord::StatementTimeout) { open_way } }
    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ]
  end

  test "asks for the address back when the event cannot be written, and again at the next start when the extension fails" do
    open_way
    with_method(Extension, :phone_way_closed, ->(*) { raise ActiveRecord::StatementTimeout }) { assert in_person { Phone::Way.turn_off } }
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last

    open_way
    Batches::PhoneWay.failing = true
    assert_equal false, in_person { Phone::Way.turn_off }
    assert_equal %w[ batches ], Phone::Way.leaving
    assert_equal ORIGIN, JSON.parse(Dir[File.join(@data_dir, "phone-way-leaving-*")].sole.then { File.read(it) })["address"]
    Batches::PhoneWay.failing = false
    Phone::Way.settle
    assert_empty Phone::Way.leaving
  end

  test "an address whose port is no longer Brain's opens nothing, and is taken back at the start" do
    open_way
    Brain::PhonePort.number = PORT + 1
    assert_nil Phone::Way.open

    Phone::Way.settle
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
    assert_nil Phone::Way.kept
    assert_equal "system", Event.last.presence
  end

  test "stays on through a start where nothing changed" do
    open_way
    Phone::Way.settle

    assert_equal ORIGIN, Phone::Way.open.origin
  end

  test "a file that is not Brain's own words opens nothing" do
    [ "", "{", "[]", "{}", "null", "1", "true", '"x"', "\xFF", { extension: "batches", address: 1, door: PORT }.to_json, { extension: "batches", address: "http://x", door: PORT }.to_json, { extension: "batches", address: ORIGIN }.to_json ].each do |text|
      Phone::Way.path.write(text)
      assert_nil Phone::Way.open, text
      assert_nothing_raised { Phone::Way.turn_off }
    end
  end

  test "a file that cannot be read opens nothing, and does not stop the turning off" do
    Phone::Way.path.mkpath
    assert_nil Phone::Way.open
    assert Phone::Way.turn_off
  end

  test "writes the port when it is not the usual one, as a browser does" do
    Batches::PhoneWay.address = "#{ORIGIN}:8444/"

    assert_equal [ "#{HOST}:8444", "#{ORIGIN}:8444" ], open_way.then { [ it.authority, it.origin ] }
    assert_equal 200, door("GET", "/celular", host: "#{HOST}:8444").status
    assert_nothing door("GET", "/celular")
  end

  test "the minute's look closes a way whose problem closes, says why, and leaves one with another problem" do
    open_way
    Batches::PhoneWay.says = { problem: { title: "Ninguém entrou na Praça", text: "Entre nela." } }
    Phone::WatchJob.perform_now
    assert_equal ORIGIN, Phone::Way.open.origin

    [ "sim", 1, nil ].each do |closes|
      Batches::PhoneWay.says = { problem: { title: "x", text: "y", closes: } }
      Phone::WatchJob.perform_now
      assert Phone::Way.open, "only `true` closes: #{closes.inspect}"
    end

    Batches::PhoneWay.says = { problem: { title: "O endereço está na praça", text: "Qualquer um chega.", closes: true } }
    Phone::WatchJob.perform_now
    assert_nil Phone::Way.kept
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
    event = Event.last
    assert_equal [ "extension_phone_way_closed", "system", ORIGIN, "O endereço está na praça" ], [ event.action, event.presence, *event.particulars.values_at("address", "why") ]

    assert_no_difference(-> { Event.count }) { Phone::WatchJob.perform_now }
  end

  test "the minute's look asks nothing with no way, and asks again for an address that is still on" do
    Batches::PhoneWay.says = ->(_) { flunk "asked with no way on" }
    Phone::WatchJob.perform_now
    Batches::PhoneWay.says = nil

    open_way
    Batches::PhoneWay.failing = true
    in_person { Phone::Way.turn_off }
    Phone::WatchJob.perform_now
    assert_equal %w[ batches ], Phone::Way.leaving
    Batches::PhoneWay.failing = false
    Phone::WatchJob.perform_now
    assert_empty Phone::Way.leaving
    assert_nil Event.last.particulars["why"], "he closed it"
    assert_equal({ "class" => "Phone::WatchJob", "schedule" => "every minute" }, YAML.load_file(Rails.root.join("config/recurring.yml")).dig("production", "phone_watch"))
  end

  test "while an address is being turned on, the look of another process takes nothing back" do
    asked = nil
    just_before(Batches::PhoneWay, :turn_on) do
      asked = elsewhere { Phone::Way.watch }
      assert_equal %w[ batches ], Phone::Way.leaving
    end
    open_way

    assert_equal [ [ :on, PORT ] ], Batches::PhoneWay.calls
    assert_equal ORIGIN, Phone::Way.open.origin
    assert asked
  end

  test "with another at it for too long, off closes the door all the same, and on is refused in words" do
    open_way
    silence_warnings { Phone::Way.const_set(:PATIENCE, 0.2) }
    File.open(File.join(@data_dir, Phone::Way::LOCK), "w") do |lock|
      lock.flock(File::LOCK_EX)
      assert_equal false, in_person { Phone::Way.turn_off }
      assert_nil Phone::Way.open
      assert_equal I18n.t("phones.refusals.busy"), assert_raises(Brain::Error::Validation) { open_way }.message
    end
    assert in_person { Phone::Way.turn_off }
  ensure
    silence_warnings { Phone::Way.const_set(:PATIENCE, 30) }
  end

  test "goes down as Brain stops, with no word to him, and the same address is up again after the start" do
    open_way
    Phone::Way.rest
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
    assert_nothing door("GET", "/celular")
    assert_equal [ nil, ORIGIN, [] ], [ Phone::Way.open, Phone::Way.resting.origin, Phone::Way.leaving ]
    assert_equal [ :resting, ORIGIN, PORT, true, false ], Brain::Extensions.phone_way("batches").then { [ it.state, it.address, it.sent_to, it.standing?, it.open? ] }

    elsewhere { Phone::Way.watch }
    assert Phone::Way.resting, "the minute's look of another process finds the lock taken until this one ends"
    stop_ends
    assert_no_difference(-> { Event.count }) { Phone::Way.settle }
    assert_equal [ [ :on, PORT ], ORIGIN, nil ], [ Batches::PhoneWay.calls.last, Phone::Way.open.origin, Phone::Way.resting ]
  end

  test "waits for a program that starts after Brain, and is up at the minute's look once it is" do
    open_and_rest
    Batches::PhoneWay.says = { problem: { title: "A Praça está desligada", text: "Ligue." } }
    Phone::Way.settle
    assert_equal [ :off, true ], Batches::PhoneWay.calls.last
    Batches::PhoneWay.says = nil
    Batches::PhoneWay.failing = true
    Phone::WatchJob.perform_now
    assert Phone::Way.resting
    Batches::PhoneWay.failing = false
    Phone::WatchJob.perform_now
    assert_equal ORIGIN, Phone::Way.open.origin
  end

  test "is not up again on another port, by another address, with another thing to accept or with the extension off" do
    { "another port" => -> { Brain::PhonePort.number = PORT + 1 }, "no port" => -> { Brain::PhonePort.number = nil }, "another address" => -> { Batches::PhoneWay.address = "https://outra-demo.rede.example" },
      "another thing" => -> { Batches::PhoneWay.says = { accept: { title: "x", text: "y", what: "outra-demo", label: "z" } } },
      "off" => -> { acting_as(:owner) { Extension.find_by!(name: "batches").turn_off } } }.each do |what, changed|
      open_and_rest
      changed.call
      Phone::Way.settle
      assert_equal [ nil, nil, [], "extension_phone_way_closed" ], [ Phone::Way.kept, Phone::Way.resting, Phone::Way.leaving, Event.last.action ], what
      assert_equal [ :off, true ], Batches::PhoneWay.calls.last, what
      Brain::PhonePort.number, Batches::PhoneWay.address, Batches::PhoneWay.says = PORT, ORIGIN, nil
      acting_as(:owner) { Extension.turn_on("batches") }
    end
  end

  test "what makes the address unsafe while Brain was stopped closes it at the start, and so does a refusal that waiting does not end" do
    open_and_rest
    Batches::PhoneWay.says = { problem: { title: "Na praça", text: "y", closes: true } }
    Phone::Way.settle
    assert_equal [ nil, "Na praça" ], [ Phone::Way.resting, Event.last.particulars["why"] ]
    Batches::PhoneWay.says = nil

    { "way" => true, "address" => false }.each do |step, waits|
      open_and_rest
      just_before(Batches::PhoneWay, :turn_on) { raise Brain::Extensions::PhoneWayRefused.new(title: "Ocupada", text: "y", step:) }
      Phone::Way.settle
      assert_equal waits, Phone::Way.resting.present?, step
      in_person { Phone::Way.turn_off }
    end
    assert_equal "Ocupada", Event.where(action: "extension_phone_way_closed").order(:id).last.particulars["why"]
  end

  test "off while it rests is off, and a stop whose extension fails keeps his word" do
    open_and_rest
    assert in_person { Phone::Way.turn_off }
    assert_equal [ nil, [] ], [ Phone::Way.resting, Phone::Way.leaving ]

    open_way
    Batches::PhoneWay.failing = true
    assert_error_reported(RuntimeError) { Phone::Way.rest }
    stop_ends
    Batches::PhoneWay.failing = false
    Phone::Way.settle
    assert_equal ORIGIN, Phone::Way.open.origin
  end

  test "a stop while the address is being put up again waits for that, and takes it down" do
    open_and_rest
    turning, go = Queue.new, Queue.new
    just_before(Batches::PhoneWay, :turn_on) { turning << true && go.pop }
    starts = Thread.new { Phone::Way.settle }
    turning.pop
    stops = Thread.new { Phone::Way.rest }
    sleep 0.3
    go << true
    [ starts, stops ].each(&:join)
    assert_equal [ [ :off, true ], nil, ORIGIN ], [ Batches::PhoneWay.calls.last, Phone::Way.kept, Phone::Way.resting.origin ]
  end

  test "a stop asks for an address that rests too: a start that failed halfway may have put it up" do
    open_and_rest
    assert_difference -> { Batches::PhoneWay.calls.size } do
      Phone::Way.rest
    end
    assert_equal [ [ :off, true ], ORIGIN ], [ Batches::PhoneWay.calls.last, Phone::Way.resting.origin ]
  end

  test "a stop that never gets the lock says so, and waits longer than a look that has it" do
    assert_operator Phone::Way::REST_PATIENCE, :>, Phone::Look::Asked::LIMIT
    assert_operator Phone::Way::REST_PATIENCE, :<, Brain::PhonePort::REST
    open_way
    stub_const(Phone::Way, :REST_PATIENCE, 0.2) do
      elsewhere { File.open(File.join(@data_dir, Phone::Way::LOCK), "w") { |lock| lock.flock(File::LOCK_EX) && assert_error_reported(Phone::Way::Failed) { Phone::Way.rest } } }
    end
    assert_equal ORIGIN, Phone::Way.open.origin, "the next start finds it as it was"
  end

  test "a process forked while the way is at work does not keep the lock" do
    open_way
    child = nil
    just_before(Batches::PhoneWay, :turn_off) { child = fork { sleep 30 and exit! } }
    in_person { Phone::Way.turn_off }
    assert File.open(File.join(@data_dir, Phone::Way::LOCK), &->(lock) { lock.flock(File::LOCK_EX | File::LOCK_NB) })
  ensure
    Process.kill("KILL", child) && Process.wait(child) if child
  end

  test "a way that is turned off as the minute's look reads it is no error" do
    open_way
    just_after(Phone::Way, :open) { FileUtils.rm_f(Phone::Way.path) }
    Phone::Way.watch
    assert_nil Phone::Way.kept
  end

  test "what a crash left open stays by his word alone" do
    open_way
    Phone::Way.settle
    assert_equal ORIGIN, Phone::Way.open.origin
    acting_as(:system) { Extension.find_by!(name: "batches").phone_way_closed(ORIGIN) }
    Phone::Way.settle
    assert_equal [ nil, [], [ :off, true ] ], [ Phone::Way.kept, Phone::Way.leaving, Batches::PhoneWay.calls.last ], "the copy he restored has it off"
  end

  test "a program of his opens by his press in person alone" do
    Batches::PhoneWay.window = Caderno::PhoneWay.window = true
    [ { presence: "agent", quote: "abre" }, { presence: "owner", via: "phone" }, { presence: "system" }, { presence: "unattended" }, {} ].each do |who|
      assert_raises(Brain::Error::ForbiddenPresence, who.inspect) { Current.set(opening_program: "batches", **who) { Phone::Way.open_program("batches") } }
    end
    [ nil, "caderno" ].each { |other| assert_raises(Brain::Error::ForbiddenPresence, "his voice, with no press for it") { in_person { Current.set(opening_program: other) { Phone::Way.open_program("batches") } } } }

    # What the extension says as the page is drawn, or as he presses another thing, opens nothing.
    tries = ->(*) { Phone::Way.open_program("batches") }
    Batches::PhoneWay.says = tries
    in_person { Current.set(opening_program: "batches") { assert_error_reported(Brain::Error::ForbiddenPresence) { Phone::Look.of("batches") } } }
    Batches::PhoneWay.says = nil
    assert_empty Batches::PhoneWay.calls

    heard = nil
    just_before(Batches::PhoneWay, :open_program) { heard = [ Current.voice, Current.opening_program, ActiveRecord::Base.current_preventing_writes ] }
    press_open "batches"
    assert_equal [ [ [ :program ] ], [ "extension", nil, true ] ], [ Batches::PhoneWay.calls, heard ]
    assert_raises(Brain::Error::Validation, "it is off") { press_open "caderno" }
    Batches::PhoneWay.window = nil
    assert_raises(Brain::Error::Validation, "it opens none") { press_open "batches" }
  end

  test "a copy he restored while Brain was stopped, which does not know of the address or has it off, does not open it" do
    File.write(File.join(@data_dir, Phone::Way::RESTING), { extension: "batches", address: ORIGIN, door: PORT }.to_json)
    Phone::Way.settle
    assert_equal [ nil, nil, [], [ [ :off, true ] ] ], [ Phone::Way.kept, Phone::Way.resting, Phone::Way.leaving, Batches::PhoneWay.calls ], "it never heard of it"

    { "had it off" => -> { acting_as(:system) { Extension.find_by!(name: "batches").phone_way_closed(ORIGIN) } },
      "had another on" => -> { acting_as(:owner) { Extension.find_by!(name: "batches").phone_way_opened("https://outra-demo.rede.example") } } }.each do |what, restored|
      open_and_rest
      restored.call
      Phone::Way.settle
      assert_equal [ nil, nil, [] ], [ Phone::Way.kept, Phone::Way.resting, Phone::Way.leaving ], what
      assert_equal [ :off, true ], Batches::PhoneWay.calls.last, what
    end
  end

  test "whether a way is on asks nothing of the extension's class, whose code would speak as he does" do
    open_way
    just_before(Batches::PhoneWay, :respond_to?) { flunk "asked in the voice of #{Current.voice}" }
    assert in_person { Phone::Way.open.standing? }
  end

  test "the start puts the address up as the system and the extension, and nothing a phone asks does it" do
    secret, = open_way && authorized
    Phone::Way.rest
    stop_ends
    %w[ / /celular /tarefas ].each { |page| assert_nothing door("GET", page, cookie: secret), page }
    assert_nothing door("POST", "/celular", params: { code: "x" })
    assert Phone::Way.resting

    heard = nil
    just_before(Batches::PhoneWay, :turn_on) { heard = [ Current.presence, Current.voice, Current.letting_in ] }
    Phone::Way.settle
    assert_equal [ [ "system", "extension", nil ], ORIGIN ], [ heard, Phone::Way.open.origin ]
  end

  test "an extension reads its own way alone: the address, the door it was sent to and how it stands" do
    assert_equal [ PORT, nil, nil, nil ], Brain::Extensions.phone_way("batches").then { [ it.port, it.address, it.sent_to, it.state ] }
    open_way
    way = Brain::Extensions.phone_way(:batches)
    assert_equal [ ORIGIN, PORT, :open, true, true ], [ way.address, way.sent_to, way.state, way.open?, way.frozen? ]
    assert_nil Brain::Extensions.phone_way("caderno").address

    Batches::PhoneWay.failing = true
    in_person { Phone::Way.turn_off }
    assert_equal [ ORIGIN, PORT, :leaving, false ], Brain::Extensions.phone_way("batches").then { [ it.address, it.sent_to, it.state, it.standing? ] }
  end

  private
    # The test's extension as a native of his that a start loaded, with its way on.
    def native_way_open
      developer_mode_on
      @test_extension.update!(kind: Extension::Native::KIND)
      native_state.update { it["on"] = %w[ batches ] }
      open_way
    end

    def open_and_rest
      open_way
      Phone::Way.rest
      stop_ends
    end

    # The process that stopped is gone, and its lock with it.
    def stop_ends = Phone::Way.instance_variable_get(:@resting_lock).close

    # In a thread of its own, as another process would hold it: `flock` tells two openings of one file apart in one process too.
    def elsewhere(&) = Thread.new { Rails.application.executor.wrap(&) }.join

    # The method of the class gives way, for the block, to one that gets the original first.
    def with_method(owner, name, instead)
      original = owner.instance_method(name)
      silence_warnings { owner.define_method(name) { |*args, **named| instead.call(original.bind(self), *args, **named) } }
      yield
    ensure
      silence_warnings { owner.define_method(name, original) }
    end
end
