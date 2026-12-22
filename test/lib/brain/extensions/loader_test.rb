require "test_helper"

# The namespace of a test-only extension whose subscriber each test sets.
module Ovens; end

# The loader reads each extension's manifest, finds its Rails engine and lets it register its points (P1-05). The
# test-only `batches` extension registers a record type, commands, a nav item, an event subscription and an import
# entry; the test-only `caderno` registers a memory provider (P1-07).
class Brain::Extensions::LoaderTest < ActiveSupport::TestCase
  include TaskTestHelper

  ROOT = Rails.root.join("test/fixtures/files/extensions")

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
  end

  teardown do
    Brain::Extensions.registry = @official
  end

  test "loads the test-only extension's manifest, engine and points" do
    Brain::Extensions::Loader.new(@registry).load(ROOT)

    assert_equal %w[ batches caderno encomendas intruder ], @registry.manifests.map(&:name)
    assert_equal "Batches::Engine", @registry.engine("batches").name
    assert_equal [ [ "batch", "BATCH" ] ], @registry.entries(:record_type).map { [ it.key, it.attributes[:prefix] ] }
    assert_equal %w[ batches.bake batches.discard batches.list batches.count encomendas.pack ], @registry.entries(:command).map(&:key)
    assert_equal [ [ "batches", "/fornadas" ] ], @registry.entries(:nav_item).map { [ it.key, it.attributes[:path] ] }
    assert_equal [ [ "task_closed", "Batches::ClosedTaskWatcher" ] ],
      @registry.entries(:subscription).map { [ it.attributes[:action], it.attributes[:to] ] }
    assert @registry.entries(:command).all? { %w[ batches encomendas ].include?(it.extension) }
    assert_equal [ [ "batches", "Batches::Importer", %w[ batch.baked ] ] ],
      @registry.entries(:import_entry).map { [ it.extension, it.attributes[:to], it.attributes[:types] ] }
    assert_equal [ [ "caderno", "Caderno::Provider" ] ], @registry.memory_providers.map { [ it.extension, it.attributes[:provider] ] }
  end

  test "registers every declared door with where it runs and the tools its agent may use" do
    Brain::Extensions::Loader.new(@registry).load(ROOT)

    board = @registry.entries(:door).find { it.key == "batch_board" }
    assert_equal [ "batches", "local", [] ], [ board.extension, board.attributes[:via], board.attributes[:tools] ]

    table = @registry.entries(:door).find { it.key == "encomendas" }
    assert_equal [ "encomendas", "agent", %w[ balcao_list_orders balcao_mark_sent ] ],
      [ table.extension, table.attributes[:via], table.attributes[:tools] ]
  end

  test "refuses a door that declares no tool for its agent, and one the same name twice" do
    root = Pathname(Dir.mktmpdir)
    root.join("rolls").mkpath
    root.join("rolls/extension.yml").write({ "name" => "rolls", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "doors" => { "rolls_table" => { "via" => "agent", "approval" => { "send" => "per_item_exact_payload" } } } }.to_yaml)

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :manifest_invalid, error.reason
    assert_equal "doors", error.details[:field]
    FileUtils.rm_rf(root.join("rolls"))

    root.join("venda/lib/venda").mkpath
    root.join("venda/extension.yml").write({ "name" => "venda", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "doors" => { "encomendas" => { "via" => "agent", "tools" => [ "venda_mark" ], "approval" => { "send" => "per_item_exact_payload" } } } }.to_yaml)
    root.join("venda/lib/venda/engine.rb").write(<<~RUBY)
      module Venda
        class Engine < ::Rails::Engine
          isolate_namespace Venda

          def self.register_points(ext) = nil
        end
      end
    RUBY
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :point_taken, error.reason
    assert_match(/'encomendas' .* registrado por encomendas/, error.message)
  ensure
    FileUtils.rm_rf root
    Object.send(:remove_const, :Venda) if defined?(Venda)
  end

  test "numbers a record of a registered type in its own sequence and records its event" do
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    require ROOT.join("batches/app/models/batches/batch.rb")

    with_batches_table do
      batch = acting_as(:owner) { Batches::Batch.bake(title: "Fornada de pão de queijo") }

      assert_equal "BATCH-0001", batch.code
      assert_equal "BATCH-0001", Codes.parse("batch-1")
      assert_equal batch, Batches::Batch.find_by_code!("BATCH-1")
      assert_equal [ "batch_baked" ], batch.events.map(&:action)
      assert_equal "BATCH-0001", batch.events.sole.code
    end
  end

  test "delivers the Core's events to the subscribed extension once they commit" do
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    require ROOT.join("batches/app/models/batches/closed_task_watcher.rb")
    Extension.create!(name: "batches", version: "1.0.0", enabled: true)
    Batches::ClosedTaskWatcher.heard.clear

    acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
    acting_as(:owner) { tasks(:forno).reopen(reason: "o forno esfriou de novo") }

    assert_equal [ "TASK-0901" ], Batches::ClosedTaskWatcher.heard
  end

  test "hands subscribers a frozen copy of the event, never the record" do
    seen = []
    deliver_task_closed_to(->(event) { seen << event })

    event = seen.sole
    assert_instance_of Brain::Extensions::Event, event
    assert_equal [ "task_closed", "TASK-0901", "owner", "owner" ], [ event.action, event.code, event.presence, event.actor_kind ]
    assert event.particulars.frozen?
    assert_raises(FrozenError) { event.particulars["how"] = "outro" }
  end

  test "keeps the Core's write when a subscriber fails, and reports the failure" do
    task = tasks(:forno)

    assert_error_reported(RuntimeError) do
      deliver_task_closed_to(->(_event) { raise "forno quebrado" })
    end
    assert task.reload.closed?
  end

  test "refuses an extension whose folder and manifest disagree on its name" do
    root = Pathname(Dir.mktmpdir)
    FileUtils.cp_r ROOT.join("batches"), root.join("loaves")

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :folder_mismatch, error.reason
    assert_empty @registry.manifests
  ensure
    FileUtils.rm_rf root
  end

  test "reads a standing approval only from an official extension: a folder elsewhere named opportunity_drive is refused" do
    root = Pathname(Dir.mktmpdir)
    root.join("opportunity_drive").mkpath
    root.join("opportunity_drive/extension.yml").write({ "name" => "opportunity_drive", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "doors" => { "opportunity_drive" => { "approval" => { "sync" => "on_enable" } } } }.to_yaml)

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :manifest_invalid, error.reason
    assert_equal "doors", error.details[:field]
  ensure
    FileUtils.rm_rf root
  end

  test "refuses an extension without its engine" do
    root = Pathname(Dir.mktmpdir)
    root.join("rolls").mkpath
    root.join("rolls/extension.yml").write({ "name" => "rolls", "version" => "1.0.0", "requires_brain" => ">=3.0 <4" }.to_yaml)

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :engine_missing, error.reason
  ensure
    FileUtils.rm_rf root
  end

  test "refuses a declared record type the extension never registers" do
    root = Pathname(Dir.mktmpdir)
    root.join("spies/lib/spies").mkpath
    root.join("spies/extension.yml").write({ "name" => "spies", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "records" => [ "spy" ] }.to_yaml)
    root.join("spies/lib/spies/engine.rb").write("module Spies\n  class Engine < ::Rails::Engine\n  end\nend\n")

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :record_unregistered, error.reason
  ensure
    FileUtils.rm_rf root
  end

  test "refuses a memory provider whose manifest does not provide memory.recall" do
    root = Pathname(Dir.mktmpdir)
    root.join("receitas/lib/receitas").mkpath
    root.join("receitas/extension.yml").write({ "name" => "receitas", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "capabilities" => [ "recipes.read" ] }.to_yaml)
    root.join("receitas/lib/receitas/engine.rb").write(<<~RUBY)
      module Receitas
        class Engine < ::Rails::Engine
          def self.register_points(ext)
            ext.memory_provider :receitas, provider: "Receitas::Provider"
          end
        end
      end
    RUBY

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :memory_capability_missing, error.reason
    assert_match "memory.recall", error.message
  ensure
    FileUtils.rm_rf root
  end

  test "refuses extensions whose dependencies cannot be met" do
    root = Pathname(Dir.mktmpdir)
    root.join("rolls/lib/rolls").mkpath
    root.join("rolls/extension.yml").write({ "name" => "rolls", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
      "requires" => { "loaves" => ">=1.0" } }.to_yaml)
    root.join("rolls/lib/rolls/engine.rb").write("module Rolls\n  class Engine < ::Rails::Engine\n  end\nend\n")

    error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Loader.new(@registry).load(root) }
    assert_equal :dependency_missing, error.reason
    assert_match "loaves", error.message
  ensure
    FileUtils.rm_rf root
  end

  test "loads nothing when there are no extensions" do
    Brain::Extensions::Loader.new(@registry).load(Rails.root.join("tmp/no-extensions-here"))

    assert_empty @registry.manifests
  end

  private
    def with_batches_table
      ActiveRecord::Base.connection.create_table(:batches_batches) do |t|
        t.string :code, null: false
        t.string :title, null: false
        t.timestamps
      end
      Batches::Batch.reset_column_information
      yield
    ensure
      ActiveRecord::Base.connection.drop_table(:batches_batches, if_exists: true)
      Batches::Batch.reset_column_information
    end

    # Subscribes a handler, as the test-only `ovens` extension, to the closing of the task `forno`, and closes it.
    def deliver_task_closed_to(handler)
      Ovens.const_set(:Probe, handler)
      manifest = Brain::Extensions::Manifest.parse("name" => "ovens", "version" => "1.0.0", "requires_brain" => ">=3.0 <4")
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).subscribe "task_closed", to: "Ovens::Probe"
      Extension.create!(name: "ovens", version: "1.0.0", enabled: true)

      acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
    ensure
      Ovens.send(:remove_const, :Probe) if Ovens.const_defined?(:Probe, false)
    end
end
