require "test_helper"

# Native code loads at a server's start only, before Rails initializes, and one that fails never stops the start (N-06,
# spec/11 §8): a refused folder, an error or an exit at `require`, a rule broken at registration, or the process dying
# while it loads (the crash marks), each leaves that one out, says why, and lets the others load.
class Brain::NativeExtensionsTest < ActiveSupport::TestCase
  include NativeFixtures

  setup do
    @registry = Brain::Extensions.registry
    Brain::Extensions.registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
    @suffix = SecureRandom.alphanumeric(6).downcase.tr("0-9", "a-j")
  end

  teardown do
    Brain::Extensions.registry = @registry
    natives.instance_variable_set(:@required, [])
    natives.instance_variable_set(:@loaded, [])
    natives.instance_variable_set(:@stray, [])
    natives.instance_variable_set(:@refused, nil)
  end

  test "loads nothing while developer mode is off, and only what the state has on when it is on" do
    good = write_native(nn("bom"), top: "File.write(#{marker("bom").to_s.inspect}, 'loaded')")
    native_state.update { it.merge!("on" => [ good.basename.to_s ]) }

    natives.boot
    assert_empty natives.required
    assert_not marker("bom").exist?

    native_state.update { it["developer_mode"] = true }
    natives.boot
    assert_equal [ good.basename.to_s ], natives.required
    assert marker("bom").exist?
    assert_nil native_state.read["loading"]
    assert_equal [ good.basename.to_s ], native_state.read["booting"], "until the start is done"

    natives.booted!
    assert_empty native_state.read["booting"]
  end

  test "an error, or an exit, at require leaves that one out with why, and the others load" do
    broken = write_native(nn("quebra"), top: "raise ArgumentError, 'o forno não acende'")
    leaving = write_native(nn("sai"), top: "exit 3")
    good = write_native(nn("bom"))
    names = [ broken, leaving, good ].map { it.basename.to_s }
    native_state.update { it.merge!("developer_mode" => true, "on" => names) }

    natives.boot

    assert_equal [ good.basename.to_s ], natives.required
    state = native_state.read
    assert_equal [ good.basename.to_s ], state["on"]
    assert_equal "load_failed", state.dig("failed", broken.basename.to_s, "reason")
    assert_match(/ArgumentError: o forno não acende \(#{broken.basename}\/lib\/#{broken.basename}\/engine\.rb:1/, state.dig("failed", broken.basename.to_s, "detail"))
    assert_no_match(/#{Regexp.escape(native_root.to_s)}/, state.dig("failed", broken.basename.to_s, "detail"), "no folder of the machine")
    assert_match "SystemExit", state.dig("failed", leaving.basename.to_s, "detail")
  end

  test "never requires a refused folder's code" do
    dir = write_native(nn("link"), top: "File.write(#{marker("link").to_s.inspect}, 'loaded')")
    File.symlink(dir.join("extension.yml"), dir.join("again.yml"))
    native_state.update { it.merge!("developer_mode" => true, "on" => [ dir.basename.to_s ]) }

    natives.boot

    assert_not marker("link").exist?
    assert_equal({ "reason" => "link" }, native_state.read.dig("failed", dir.basename.to_s))
  end

  # Kill-point rows: the process died inside a start.
  test "a start that finds a crash mark starts without the extension the last one died on, and never loops on it" do
    loading, booting_a, booting_b = nn("carrega"), nn("inicia"), nn("tambem")
    [ loading, booting_a, booting_b ].each { write_native(it) }
    native_state.update { it.merge!("developer_mode" => true, "on" => [ loading, booting_a, booting_b ], "loading" => loading) }

    natives.boot

    state = native_state.read
    assert_equal "crashed_loading", state.dig("failed", loading, "reason")
    assert_equal [ booting_a, booting_b ], natives.required

    natives.instance_variable_set(:@required, [])
    native_state.update { it.merge!("on" => [ booting_a, booting_b ], "booting" => [ booting_a, booting_b ], "loading" => nil) }
    natives.boot
    state = native_state.read
    assert_equal %w[ crashed_booting crashed_booting ], [ booting_a, booting_b ].map { state.dig("failed", it, "reason") }
    assert_empty state["on"]
    assert_empty natives.required
  end

  # Issue 288: the watchdog began this start in the place of one that hung.
  test "a start in the place of one that hung says so of each, once, and is bounded only when it loads something" do
    loading, booting = nn("trava"), nn("junto")
    [ loading, booting ].each { write_native(it) }
    native_state.update { it.merge!("developer_mode" => true, "on" => [ loading, booting ], "loading" => loading, "booting" => [ loading, booting ]) }
    bound = Class.new { attr_reader(:seen) && def start = tap { (@seen ||= []) << :start }; def stop = @seen << :stop }.new
    ENV[natives::Watchdog::HUNG] = "1"

    natives.boot(bound:)
    assert_equal %w[ hung_loading hung_booting ], [ loading, booting ].map { native_state.read.dig("failed", it, "reason") }
    assert_not ENV.key?(natives::Watchdog::HUNG)
    natives.booted!
    assert_nil bound.seen

    native_state.update { it["on"] = [ booting ] }
    marked = nil
    natives.boot(bound: Class.new { define_method(:start) { marked = Brain::NativeExtensions.then { [ it.state.read["booting"], it.required.dup ] }; bound.start } }.new)
    assert_equal [ [ booting ], [] ], marked, "the crash mark is on the disk before anything may end the start, and no code runs unbounded"
    assert_equal [ booting ], natives.required
    natives.booted!
    natives.booted!
    assert_equal %i[ start stop ], bound.seen
  ensure
    ENV.delete(natives::Watchdog::HUNG)
  end

  # The disk refuses the boot file (ENOSPC, EIO, EACCES): a start must never fail for it, or the service manager starts
  # Brain again and again (review-pitfalls 15). It writes nothing when there is nothing to recover or to load, and when it
  # cannot write it starts on the Core alone, never requiring code whose crash mark was not written.
  test "a start with nothing to recover and nothing to load never writes the boot file" do
    native_state.update { it.merge!("developer_mode" => false, "on" => [ nn("bom") ]) }
    writes = on_a_full_disk { natives.boot }
    assert_empty writes, "developer mode off"

    native_state.update { it.merge!("developer_mode" => true, "on" => []) }
    writes = on_a_full_disk { natives.boot }
    assert_empty writes, "nothing on"
  end

  test "a start on a disk that refuses the boot file comes up on the Core alone, never raising" do
    good = write_native(nn("bom"), top: "File.write(#{marker("disco").to_s.inspect}, 'loaded')")
    native_state.update { it.merge!("developer_mode" => true, "on" => [ good.basename.to_s ]) }

    on_a_full_disk { natives.boot }
    assert_empty natives.required
    assert_not marker("disco").exist?, "no code whose crash mark was not written"

    native_state.update { it["loading"] = good.basename.to_s }
    on_a_full_disk { natives.boot }
    assert_empty natives.required, "a crash mark it cannot clear leaves everything out"

    native_state.update { it.merge!("loading" => nil, "booting" => [ good.basename.to_s ]) }
    on_a_full_disk { natives.booted! }
    assert_equal [ good.basename.to_s ], native_state.read["booting"], "the mark stays, and the next start leaves it out"
  end

  test "registering on a disk that refuses the boot file takes the broken one out and never raises" do
    breaking = write_native(nn("regra"), engine: "def self.register_points(ext)\n  raise 'quebrou no meio'\nend")
    native_state.update { it.merge!("developer_mode" => true, "on" => [ breaking.basename.to_s ]) }
    natives.boot

    on_a_full_disk do
      natives.register(Brain::Extensions.registry)
      natives.tell_refused
    end

    assert_empty natives.loaded
    assert_nil Brain::Extensions.registry.manifest(breaking.basename.to_s)
  end

  # A require that fails after `class Engine < ::Rails::Engine` ran leaves a Railtie Rails still initializes: its code
  # runs, so the guarantees are suspended, and Brain starts again once so the next start comes up without it.
  test "an Engine that raises inside its own body is counted as running, and Brain starts again once without it" do
    half = write_native(nn("meio"), engine: "raise ArgumentError, 'a estufa quebrou no meio'")
    name = half.basename.to_s
    native_state.update { it.merge!("developer_mode" => true, "on" => [ name ]) }

    natives.boot

    assert_empty natives.required, "never registered"
    assert_equal [ name ], natives.running
    assert_includes Extension::Natives.running, name
    failure = native_state.read.dig("failed", name)
    assert_equal [ "load_failed", true ], failure.values_at("reason", "stray")
    assert_match "a estufa quebrou no meio", failure["detail"]

    Extension::Natives.sync_now
    Extension::Natives.sync_now
    assert_equal 1, @restarts, "one restart, never a loop"

    natives.instance_variable_set(:@stray, [])
    natives.boot
    assert_empty natives.running, "the next start leaves it out"
  end

  test "registers each one alone: one that breaks a rule is taken out whole, the others stay, and an official keeps its name" do
    good = write_native(nn("bom"), engine: "def self.register_points(ext)\n  ext.command '#{nn("bom")}.assar', summary: 'forno.commands.assar', kind: 'fact', inverse: '#{nn("bom")}.assar'\nend")
    breaking = write_native(nn("regra"), engine: "def self.register_points(ext)\n  ext.command '#{nn("regra")}.assar', summary: 'forno.commands.assar', kind: 'fact', inverse: '#{nn("regra")}.assar'\n  raise 'quebrou no meio'\nend")
    native_root.join("processes").then { FileUtils.mkdir_p(it.join("lib/processes")) }
    native_root.join("processes/extension.yml").write({ "name" => "processes", "version" => "9.0.0", "requires_brain" => ">=3.0 <4" }.to_yaml)
    native_root.join("processes/lib/processes/engine.rb").write("# the official's engine is already loaded\n")
    names = [ good, breaking ].map { it.basename.to_s } + [ "processes" ]
    native_state.update { it.merge!("developer_mode" => true, "on" => names) }
    natives.boot

    natives.register(Brain::Extensions.registry)

    registry = Brain::Extensions.registry
    assert_equal [ good.basename.to_s ], natives.loaded
    assert registry.command("#{nn("bom")}.assar")
    assert_nil registry.command("#{nn("regra")}.assar"), "nothing of the one that failed is left"
    assert_nil registry.manifest(nn("regra"))
    assert_not_equal "9.0.0", registry.manifest("processes").version, "the official keeps its name"
    assert_empty native_state.read["failed"], "why waits for the texts"
    assert_includes native_state.read["booting"], nn("regra"), "a start that dies before it is told leaves it out"

    natives.tell_refused
    state = native_state.read
    assert_equal "register_failed", state.dig("failed", nn("regra"), "reason")
    assert_equal "register_failed", state.dig("failed", "processes", "reason")

    native_state.update { it["failed"] = {} }
    natives.tell_refused
    assert_empty native_state.read["failed"], "told once"
  end

  test "reads a state that is not Brain's own as empty, and writes it whole" do
    native_state.path.dirname.mkpath
    [ "not json", JSON.generate([ 1 ]), JSON.generate({ "on" => [ "../x", "Forno", "bom_forno" ], "developer_mode" => "yes" }) ].each do |text|
      native_state.path.write(text)
      state = native_state.read
      assert_equal false, state["developer_mode"], text
      assert_equal [ "bom_forno" ] & state["on"], state["on"], text
    end
    native_state.path.write("x" * (Brain::NativeExtensions::State::MAX_BYTES + 1))
    assert_empty native_state.read["on"]

    native_state.update { it["on"] = [ "bom_forno" ] }
    assert_equal [ "bom_forno" ], native_state.read["on"]
    assert_empty native_state.path.dirname.glob("*.partial"), "no draft is left"
    assert_equal 0o600, native_state.path.stat.mode & 0o777
  end

  test "describes an error in a few words: its own cause, no folder of the machine, no control character" do
    error = begin
      begin
        raise "a estufa\u2028esquentou\u0085 em #{native_root}/forno/x.rb e /opt/forno/receitas/y.rb"
      rescue => cause
        raise StandardError, "all later migrations canceled"
      end
    rescue => outer
      outer
    end

    words = natives.describe(error)

    assert_match "RuntimeError: a estufa esquentou  em forno/x.rb e y.rb", words
    assert_no_match(/opt|\u2028|\u0085/, words)
  end

  test "loads native code only at a server's start: never in a task, a test, a check or the updater's Core-only runs" do
    assert_not natives.boot?, "a test, or a task, is no server"
    assert_match(/Brain::NativeExtensions\.boot\(bound: Brain::NativeExtensions::Watchdog\.new\) if Brain::NativeExtensions\.boot\?\n.*\nRails\.application\.initialize!/m,
      Rails.root.join("config/environment.rb").read, "before Rails initializes, bounded, and only then")
    assert_includes Rails.root.join("bin/brain-updater").read, %("BRAIN_CORE_ONLY" => "1"), "the new release's migration and health check judge the Core alone"
    assert_includes Rails.root.join("bin/brain-native-check").read, %(ENV["BRAIN_CORE_ONLY"] = "1")
  end

  private
    def natives = Brain::NativeExtensions

    def nn(base) = "f#{@suffix}_#{base}"

    def marker(label) = Brain::NativeExtensions.data_dir.join("marker-#{label}")

    # Runs the block with a boot file whose every write the disk refuses (ENOSPC at the flush), and answers the writes
    # that were tried.
    def on_a_full_disk
      writes = []
      full = Object.new
      full.define_singleton_method(:sync) { |_| writes << :sync; raise Errno::ENOSPC }
      full.define_singleton_method(:dir) { |_| writes << :dir }
      refusing = Brain::NativeExtensions::State.new(natives.data_dir, durable: full)
      original = natives.method(:state)
      natives.define_singleton_method(:state) { refusing }
      yield
      writes
    ensure
      natives.define_singleton_method(:state, original)
    end
end
