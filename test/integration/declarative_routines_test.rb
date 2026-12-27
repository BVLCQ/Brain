require "test_helper"
require "support/package_fixtures"
require "support/child_brain"

# The routines a package declares (P7-01e, ADR-0030 item 19): a step of Auto-sync's round that calls one of its own commands
# with nobody there, as those of any other extension do.
class DeclarativeRoutinesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, ChildBrain, PackageFixtures

  STEP = "pedidos_demo_conferir"
  LABEL = "“Conferir”, da extensão “Demo pedidos_demo”"

  setup { stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]") }

  test "runs in the round, after the agent's step, as its extension with nobody there, and says how many it saw" do
    with_routine do
      turn_on_package
      acting_as(:owner) { 2.times { add_order } }
      spoke = nil
      watch_lists(-> { spoke = [ Current.presence, Current.acting_extension, Current.command, Current.voice ] }) do
        run = round
        step = run.steps.find_by!(key: STEP)
        assert_equal [ LABEL, "feito", "Rotina de “Demo pedidos_demo” concluída: 2 registros." ], [ step.label, step.state, step.message ]
        assert_equal run.steps.find_by!(key: "agent").position + 1, step.position
      end
      assert_equal [ "system", "pedidos_demo", "pedidos_demo.list", "extension" ], spoke
      assert Run.kinds.fetch("auto_sync")[STEP].idempotent, "it only reads"

      host! "127.0.0.1:3000"
      get dev_session_path
      get "/configuracoes/rotina"
      assert_select "[data-step=?][data-state=feito] .badge", STEP, text: "Demo pedidos_demo"
    end
  end

  test "is skipped with its extension off, goes with its package, and fails alone" do
    with_routine do
      assert_equal [ "pulado", "extensão “Demo pedidos_demo” desligada: nada a rodar" ], round.steps.find_by!(key: STEP).then { [ it.state, it.message ] }

      turn_on_package
      watch_lists(-> { raise "falhou" }) do
        run = round
        assert_equal [ "falhou", true ], [ run.steps.find_by!(key: STEP).state, run.succeeded? ]
      end

      FileUtils.rm_rf(@packages.join("pedidos_demo"))
      read_packages
      assert_nil Run.kinds.fetch("auto_sync")[STEP]
      assert_not round.steps.exists?(key: STEP)
    end
  end

  test "refuses as it loads a routine nobody could answer for, or that names nothing" do
    { "it writes" => "create", "it moves" => "move", "it needs a code" => "show", "his alone" => "devolver", "no command" => nil, "another's command" => "health.checks", "no such command" => "sumido" }.each do |why, command|
      assert_reason :package_routine, why, routines: { "conferir" => command }
    end
    { "never in the round" => { "in" => nil }, "a name Rails would print raw" => { "name" => "ver_html" }, "a name that is no text" => { "name" => true }, "a time of its own" => { "at" => "03:00" }, "another place" => { "in" => "cron" } }.each do |why, change|
      routine = { "name" => "conferir", "in" => "auto_sync", "command" => "list" }.merge(change).compact
      assert_reason why.in?([ "a time of its own", "another place" ]) ? :manifest_invalid : :package_routine, why, manifest: { "routines" => [ routine ] }
    end
    assert_reason :manifest_invalid, "no list", manifest: { "routines" => "list" }
    assert_reason :package_list, "too many", manifest: { "routines" => (1..33).map { { "name" => "r#{it}", "in" => "auto_sync", "command" => "list" } } }
    assert_reason :package_part, "no word for it", routines: { "conferir" => "list" }, labels: labels_of("pedidos_demo", RECORDS).deep_merge("pedidos_demo" => { "routines" => {} })
    # Every act that writes needs a field or a code today too, so the class is judged here by itself.
    { "fact" => true, "owner_act" => true, "door" => true, "autonomous" => false }.each do |kind, refused|
      with_list_as(kind) { refused ? assert_reason(:package_routine, kind, routines: { "conferir" => "list" }) : read(write_records(routines: { "conferir" => "list" })) }
    end
    error = assert_reason(:package_routine, "it writes", routines: { "conferir" => "create" })
    assert_equal "A rotina “conferir” não serve. Uma rotina roda sozinha no Auto-sync (in: auto_sync) e chama um comando do pacote que não peça nenhum campo e que só leia, ou que possa escrever sem você.", error.message
  end

  # Two processes of a real start each look at the schedule, hours after a time the machine slept through.
  test "is in the round of a real start, which runs once for its time with two processes looking after a sleep" do
    write_records(templates: { "resumo" => "{{ records.pedido | size }}" }, routines: { "conferir" => "list" })
    data = child_brain.join("data").tap(&:mkpath)
    FileUtils.cp_r(@packages, data.join("extensions"), preserve: true)
    env = { "RAILS_ENV" => "development", "BRAIN_DATA_DIR" => data.to_s, "QUEUE_DATABASE_URL" => "sqlite3:#{child_brain.join("queue.sqlite3")}", "CABLE_DATABASE_URL" => "sqlite3:#{child_brain.join("cable.sqlite3")}" }

    ready = child_result(<<~'RUBY', env)
      ActiveJob::Base.queue_adapter = :test
      Current.set(presence: "owner") do
        Extension.turn_on("pedidos_demo")
        Preference.current.change_auto_sync(enabled: true, catch_up: true)
        Preference.current.add_auto_sync_time("00:00")
      end
      puts "RESULT" + { broken: Brain::Extensions.registry.broken.keys, kinds: Export::Kind.on.map(&:key), steps: Run.kinds.fetch("auto_sync").steps.map(&:key) }.to_json
    RUBY
    assert_empty ready["broken"]
    assert_includes ready["kinds"], "pedidos_demo_resumo"
    assert_includes ready["steps"], STEP

    look = <<~'RUBY'
      ActiveJob::Base.queue_adapter = :test
      sleep 0.05 until Time.now.to_f > Integer(ENV.fetch("LOOK_AT"))
      Current.set(presence: "system") { AutoSync::Schedule.tick }
      rounds = Run.where(kind: AutoSync::KIND).where("json_extract(arguments, '$.slot') = '00:00'")
      puts "RESULT" + { rounds: rounds.count, labels: rounds.sole.steps.pluck(:label), read: Current.set(presence: "system") { Brain::Extensions.routine("pedidos_demo", "conferir")["total"] } }.to_json
    RUBY
    at = (Time.now.to_i + 10).to_s
    looks = Array.new(2) { Thread.new { child_result(look, env.merge("LOOK_AT" => at)) } }.map(&:value)

    assert_equal [ 1, 1 ], looks.pluck("rounds")
    assert_equal [ 0, 0 ], looks.pluck("read")
    looks.each { assert_includes it["labels"], LABEL }
  end

  private
    def with_routine
      write_records(routines: { "conferir" => "list" })
      with_packages do |registry|
        assert_empty registry.broken
        yield
      end
    end

    def round = acting_as(:owner) { AutoSync.start_now }.tap(&:execute_now).reload

    # Runs the block with what a list answers watched, or broken, as it starts.
    def watch_lists(watcher)
      singleton = ExtensionRecord.singleton_class
      singleton.prepend(Module.new { define_method(:readings) { |*given| ExtensionRecord.instance_variable_get(:@watcher)&.call; super(*given) } }) unless singleton.instance_variable_get(:@watched)
      singleton.instance_variable_set(:@watched, true)
      ExtensionRecord.instance_variable_set(:@watcher, watcher)
      yield
    ensure
      ExtensionRecord.instance_variable_set(:@watcher, nil)
    end

    def read(dir) = Brain::Extensions::Declarative::Package.read(dir, reserved: Brain::Extensions::Declarative::Reserved.new(Brain::Extensions.registry))

    def with_list_as(kind)
      commands, acts = Brain::Extensions::Declarative::Command, Brain::Extensions::Declarative::Command::ACTS
      set = ->(value) { commands.send(:remove_const, :ACTS); commands.const_set(:ACTS, value) }
      set.(acts.merge("list" => { kind: }))
      yield
    ensure
      set.(acts)
    end

    def assert_reason(reason, why, **package)
      error = assert_raises(Brain::Extensions::Refused, why) { read(write_records(**package)) }
      assert_equal reason, error.reason, why
      assert_no_match(/translation missing|%\{/i, error.message)
      error
    end
end
