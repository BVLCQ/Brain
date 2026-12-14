require "test_helper"

# The registry of extension points (spec/11 §3) and the rules each point inherits: code prefixes never collide with
# the Core's or another extension's (R13), writing commands declare their undo (R11), and nothing registers twice.
class Brain::Extensions::RegistryTest < ActiveSupport::TestCase
  setup do
    @registry = Brain::Extensions::Registry.new
  end

  test "names every point of spec/11 §3 and the event subscription" do
    assert_equal %i[ record_type command nav_item record_tab home_block jump_action review_item_kind skill routine source_kind
      door export_kind memory_provider health_check settings_panel wizard_step import_entry subscription ],
      Brain::Extensions::Registry::POINTS
  end

  test "registers each point under its extension" do
    points = points_for("batches", records: %w[ batch ])
    points.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
    points.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard"
    points.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
    points.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
    points.health_check :oven, label: "batches.health.oven"

    assert_equal [ [ "batches", "batch", { model: "Batches::Batch", prefix: "BATCH" } ] ], listed(:record_type)
    assert_equal [ "batches.bake" ], @registry.entries(:command).map(&:key)
    assert_equal({ summary: "batches.commands.bake", kind: "fact", gate: "none", inverse: "batches.discard", irreversible: nil },
      @registry.entries(:command).first.attributes)
    assert_equal [ [ "batches", "batches", { label: "batches.nav.label", path: "/fornadas" } ] ], listed(:nav_item)
    assert_equal [ "task_closed" ], @registry.entries(:subscription).map { it.attributes[:action] }
    assert_equal [ "oven" ], @registry.entries(:health_check).map(&:key)
    assert_equal({ "BATCH" => 4 }, @registry.code_widths)
  end

  test "refuses a code prefix the Core already uses" do
    points = points_for("batches", records: %w[ batch ])

    %w[ TASK GOAL PROJ OPP FOCUS ].each do |prefix|
      assert_refused(:prefix_taken) { points.record_type :batch, model: "Batches::Batch", prefix: }
    end
    assert_empty @registry.code_widths
  end

  test "refuses a code prefix another extension registered" do
    points_for("batches", records: %w[ batch ]).record_type :batch, model: "Batches::Batch", prefix: "BATCH"

    error = assert_refused(:prefix_taken) do
      points_for("loaves", records: %w[ loaf ]).record_type :loaf, model: "Loaves::Loaf", prefix: "BATCH"
    end
    assert_match "batches", error.message
    assert_equal({ "BATCH" => 4 }, @registry.code_widths)
  end

  test "refuses a malformed code prefix" do
    points = points_for("batches", records: %w[ batch ])

    [ "", "B", "batch", "BATCH-", "BAT CH", "FORNAÇÃO", "BATCH1", "ABCDEFGHIJK", "BATCH\u2028" ].each do |prefix|
      assert_refused(:prefix_invalid) { points.record_type :batch, model: "Batches::Batch", prefix: }
    end
  end

  test "refuses a record type the manifest does not declare" do
    assert_refused(:record_undeclared) do
      points_for("batches", records: []).record_type :batch, model: "Batches::Batch", prefix: "BATCH"
    end
  end

  test "refuses a record type, command, nav item or subscription registered twice" do
    points = points_for("batches", records: %w[ batch ])
    points.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
    points.command "batches.bake", summary: "batches.commands.bake", kind: "read"
    points.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
    points.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"

    assert_refused(:point_taken) { points.record_type :batch, model: "Batches::Other", prefix: "OTHER" }
    assert_refused(:point_taken) { points_for("loaves").command "batches.bake", summary: "loaves.commands.bake", kind: "read" }
    assert_refused(:point_taken) { points_for("rolls").nav_item :batches, label: "rolls.nav.label", path: "/paes" }
    assert_refused(:point_taken) { points.subscribe "task_closed", to: "Batches::ClosedTaskWatcher" }
  end

  test "lets two extensions hear the same event" do
    points_for("batches").subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
    points_for("loaves").subscribe "task_closed", to: "Loaves::ClosedTaskWatcher"

    assert_equal %w[ batches loaves ], @registry.entries(:subscription).map(&:extension)
  end

  test "refuses a writing command without its undo, and a malformed command" do
    points = points_for("batches")

    assert_refused(:command_undo) { points.command "batches.bake", summary: "batches.commands.bake", kind: "fact" }
    assert_refused(:command_undo) do
      points.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard", irreversible: "forno"
    end
    assert_refused(:command_invalid) { points.command "bake", summary: "batches.commands.bake", kind: "read" }
    assert_refused(:command_invalid) { points.command "Batches.Bake", summary: "batches.commands.bake", kind: "read" }
    assert_refused(:command_invalid) { points.command "batches.bake", summary: "Registra uma fornada.", kind: "read" }
    assert_refused(:command_invalid) { points.command "batches.bake", summary: "batches.commands.bake", kind: "admin" }
    assert_refused(:command_invalid) { points.command "batches.bake", summary: "batches.commands.bake", kind: "read", gate: "ok" }

    points.command "batches.discard", summary: "batches.commands.discard", kind: "owner_act", irreversible: "a fornada foi comida"
    assert_equal [ "batches.discard" ], @registry.entries(:command).map(&:key)
  end

  test "refuses a nav item with a raw label or a path that leaves the app" do
    points = points_for("batches")

    assert_refused(:nav_item_invalid) { points.nav_item :batches, label: "Fornadas", path: "/fornadas" }
    [ "fornadas", "//example.com", "https://example.com/fornadas", "/fornadas?x=1", "/forn adas" ].each do |path|
      assert_refused(:nav_item_invalid) { points.nav_item :batches, label: "batches.nav.label", path: }
    end
  end

  test "refuses a subscription outside the extension's own namespace" do
    points = points_for("batches")

    assert_refused(:subscription_invalid) { points.subscribe "task_closed", to: "Task" }
    assert_refused(:subscription_invalid) { points.subscribe "task_closed", to: "Loaves::Watcher" }
    assert_refused(:subscription_invalid) { points.subscribe "task closed", to: "Batches::Watcher" }
  end

  test "refuses a second extension with the same name" do
    @registry.add(manifest("batches"))

    assert_refused(:name_taken) { @registry.add(manifest("batches")) }
  end

  test "finds the record type of a model" do
    points_for("batches", records: %w[ batch ]).record_type :batch, model: "Batches::Batch", prefix: "BATCH"

    assert_equal "BATCH", @registry.record_type_of("Batches::Batch").attributes[:prefix]
    assert_nil @registry.record_type_of("Batches::Loaf")
  end

  private
    def manifest(name, records: [])
      Brain::Extensions::Manifest.parse("name" => name, "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "records" => records)
    end

    def points_for(name, records: [])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest(name, records:)))
    end

    def listed(point)
      @registry.entries(point).map { [ it.extension, it.key, it.attributes ] }
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
