require "test_helper"

# The registry of extension points (spec/11 §3) and the rules each point inherits: code prefixes never collide with
# the Core's or another extension's (R13), writing commands declare their undo (R11), and nothing registers twice.
class Brain::Extensions::RegistryTest < ActiveSupport::TestCase
  setup do
    @registry = Brain::Extensions::Registry.new
  end

  test "names every point of spec/11 §3 and the event subscription" do
    assert_equal %i[ record_type command nav_item page record_tab home_block jump_action review_item_kind skill routine
      source_kind door export_kind resource memory_provider health_check settings_panel wizard_step import_entry instance_import phone_way subscription ],
      Brain::Extensions::Registry::POINTS
  end

  test "registers each point under its extension" do
    points = points_for("batches", records: %w[ batch ])
    points.record_type :batch, model: "Batches::Batch", prefix: "BATCH"
    points.command "batches.bake", summary: "batches.commands.bake", kind: "fact", inverse: "batches.discard"
    points.nav_item :batches, label: "batches.nav.label", path: "/fornadas"
    points.subscribe "task_closed", to: "Batches::ClosedTaskWatcher"
    points.health_check :oven, label: "batches.health.oven", with: "Batches::OvenCheck"

    assert_equal [ [ "batches", "batch", { model: "Batches::Batch", prefix: "BATCH" } ] ], listed(:record_type)
    assert_equal [ "batches.bake" ], @registry.entries(:command).map(&:key)
    assert_equal({ summary: "batches.commands.bake", kind: "fact", gate: "none", inverse: "batches.discard", irreversible: nil },
      @registry.entries(:command).first.attributes)
    assert_equal [ [ "batches", "batches", { label: "batches.nav.label", path: "/fornadas", section: :more } ] ], listed(:nav_item)
    assert_equal [ "task_closed" ], @registry.entries(:subscription).map { it.attributes[:action] }
    assert_equal [ "oven" ], @registry.entries(:health_check).map(&:key)
    assert_equal({ "BATCH" => 4 }, @registry.code_widths)
  end

  test "refuses a code prefix the Core already uses" do
    points = points_for("batches", records: %w[ batch ])

    %w[ TASK GOAL PROJ ASK PUB ].each do |prefix|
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

  test "keeps the table a record type declares, and refuses one that is not a table name" do
    points = points_for("batches", records: %w[ batch ])

    [ "", "Batches", "batches batches", "batches;drop", "batches_\u2028", 7, "tasks", "batchesx", "loaves_rows" ].each do |table|
      assert_refused(:point_invalid) { points.record_type :batch, model: "Batches::Batch", prefix: "BATCH", table: }
    end

    points.record_type :batch, model: "Batches::Batch", prefix: "BATCH", table: "batches_loaf_rows"
    assert_equal [ [ "batches", "batch", { model: "Batches::Batch", prefix: "BATCH", table: "batches_loaf_rows" } ] ], listed(:record_type)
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
    assert_refused(:point_taken) { points.command "batches.bake", summary: "batches.commands.bake", kind: "read" }
    assert_refused(:point_taken) { points_for("rolls").nav_item :batches, label: "rolls.nav.label", path: "/paes" }
    assert_refused(:point_taken) { points.subscribe "task_closed", to: "Batches::ClosedTaskWatcher" }
  end

  test "registers a served command with the address, class and params the Core answers it by" do
    points = points_for("batches")
    points.command "batches.list", summary: "batches.commands.list", kind: "read", with: "Batches::Listing", path: "/batches/list",
      params: { limit: :integer }, example: { limit: 2 }, ui: "batches.commands.no_ui.list", owner_word: "it only lists"

    assert_equal({ summary: "batches.commands.list", kind: "read", gate: "none", inverse: nil, irreversible: nil, with: "Batches::Listing",
      path: "/batches/list", verb: "get", params: { limit: :integer }, example: { limit: 2 }, ui: "batches.commands.no_ui.list",
      owner_word: "it only lists", attended: false, in_person: false, phone: false },
      @registry.entries(:command).first.attributes)
  end

  test "refuses a served command that the Core could not answer like its own" do
    points = points_for("batches")
    served = { summary: "batches.commands.list", kind: "read", with: "Batches::Listing", path: "/batches/list", example: {}, ui: true }

    [
      { with: "Task" }, { with: "Loaves::Listing" }, { path: "/fornadas/list" }, { path: "/batches" }, { path: "/tarefas" }, { path: "/batches/List" },
      { verb: "post" }, { verb: "trace" }, { example: nil }, { example: { limit: 2 } }, { params: { limit: :money } }, { ui: false }, { ui: "Sem botão" }
    ].each do |wrong|
      assert_refused(:command_invalid, :path_taken) { points.command "batches.list", **served.merge(wrong) }
    end
    assert_refused(:command_invalid) { points.command "batches.list", summary: "batches.commands.list", kind: "read", path: "/batches/list" }
    assert_refused(:command_invalid) { points.command "batches.list", summary: "batches.commands.list", kind: "read", params: { limit: :integer } }
    assert_empty @registry.entries(:command)
  end

  test "refuses an extension named like a Core command area or MCP tool, whose commands would take the Core's names" do
    (Brain::Extensions::Points::CORE_COMMAND_AREAS + Brain::Extensions::Points::CORE_TOOL_AREAS).each do |area|
      assert_refused(:command_area) { points_for(area).command "#{area}.list", summary: "batches.commands.list", kind: "read" }
    end
  end

  test "refuses a page at an address a served command answers by GET" do
    points = points_for("batches")
    points.command "batches.list", summary: "batches.commands.list", kind: "read", with: "Batches::Listing", path: "/batches/list", example: {}, ui: true

    assert_refused(:path_taken) { points.page :shelf, path: "/batches/list", title: "batches.nav.label", template: "batches/pages/shelf" }
  end

  test "refuses a served command's address when another command or a page already answers there" do
    points = points_for("batches")
    served = { summary: "batches.commands.list", kind: "read", with: "Batches::Listing", path: "/batches/list", example: {}, ui: true }
    points.command "batches.list", **served
    points.page :batches, path: "/batches/shelf", title: "batches.nav.label", template: "batches/pages/shelf"

    assert_refused(:path_taken) { points.command "batches.other", **served }
    assert_refused(:path_taken) { points.command "batches.shelf", **served, path: "/batches/shelf" }
    points.command "batches.write", summary: "batches.commands.bake", kind: "fact", irreversible: "batches.commands.no_ui.bake", with: "Batches::Bake",
      path: "/batches/list", example: {}, ui: true
    assert_equal %w[ get post ], @registry.entries(:command).map { it.attributes[:verb] }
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

  test "registers a memory provider of the extension's own" do
    points_for("caderno").memory_provider :caderno, provider: "Caderno::Provider"

    assert_equal [ [ "caderno", "caderno", { provider: "Caderno::Provider" } ] ], listed(:memory_provider)
    assert_equal "Caderno::Provider", @registry.memory_provider_of("caderno").attributes[:provider]
    assert_equal %w[ caderno ], @registry.memory_providers.map(&:extension)
    assert_nil @registry.memory_provider_of("batches")
  end

  test "refuses a memory provider outside the extension's namespace, or malformed" do
    points = points_for("caderno")

    [ "Task", "Batches::Provider", "Caderno", "caderno::provider", "Caderno::Provider\u2028", "Caderno::Pro vider", "" ].each do |provider|
      assert_refused(:memory_provider_invalid) { points.memory_provider :caderno, provider: }
    end
    [ "Caderno", "cader no", "caderno\u2029", "" ].each do |key|
      assert_refused(:memory_provider_invalid) { points.memory_provider key, provider: "Caderno::Provider" }
    end
    assert_empty @registry.memory_providers
  end

  test "refuses a second memory provider from the same extension" do
    points = points_for("caderno")
    points.memory_provider :caderno, provider: "Caderno::Provider"

    assert_refused(:memory_provider_invalid) { points.memory_provider :rascunho, provider: "Caderno::Rascunho" }
    assert_refused(:point_taken) { points_for("receitas").memory_provider :caderno, provider: "Receitas::Provider" }
    assert_equal %w[ caderno ], @registry.memory_providers.map(&:key)
  end

  test "registers an import entry with the Brain 2 types it accepts" do
    points_for("batches").import_entry :batches, to: "Batches::Importer", types: %w[ batch.baked doc.linked ]
    points_for("loaves").import_entry :loaves, to: "Loaves::Importer", types: %w[ doc.linked ]

    assert_equal [ [ "batches", "batches", { to: "Batches::Importer", types: %w[ batch.baked doc.linked ] } ],
      [ "loaves", "loaves", { to: "Loaves::Importer", types: %w[ doc.linked ] } ] ], listed(:import_entry)
    assert_equal "Loaves::Importer", @registry.import_entry_of("loaves").attributes[:to]
    assert @registry.import_entry_of("batches").attributes[:types].frozen?
    assert_nil @registry.import_entry_of("caderno")
  end

  test "refuses an import entry with malformed or repeated types" do
    points = points_for("batches")

    [ [], "batch.baked", %w[ batch ], %w[ Batch.baked ], %w[ batch.baked.again ], %w[ batch-1.baked ], [ "batch.baked\u2028" ],
      [ "batch.baked\u0085" ], [ "batch.\u2029baked" ], [ :"batch.baked" ], %w[ batch.baked batch.baked ] ].each do |types|
      assert_refused(:import_entry_invalid) { points.import_entry :batches, to: "Batches::Importer", types: }
    end
    assert_empty @registry.entries(:import_entry)
  end

  test "refuses an import entry outside the extension's namespace, or a second one" do
    points = points_for("batches")

    [ "Task", "Loaves::Importer", "Batches", "Batches::Importer\u2028" ].each do |to|
      assert_refused(:import_entry_invalid) { points.import_entry :batches, to:, types: %w[ batch.baked ] }
    end
    points.import_entry :batches, to: "Batches::Importer", types: %w[ batch.baked ]
    assert_refused(:import_entry_invalid) { points.import_entry :fornadas, to: "Batches::Other", types: %w[ batch.discarded ] }
    assert_equal %w[ batches ], @registry.entries(:import_entry).map(&:key)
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

    def assert_refused(*reasons, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_includes reasons, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end
end
