require "test_helper"

# The namespace of a test-only extension whose import entry each test sets.
module Levain; end

# Import entries (P1-07, spec/09, spec/11 §3): `brain2_import` writes an extension's Brain 2 records through the entry
# that extension registered. The test-only `batches` accepts `batch.baked` and writes each through Batch.bake.
class Brain::Extensions::ImportTest < ActiveSupport::TestCase
  include TaskTestHelper

  ROOT = Rails.root.join("test/fixtures/files/extensions")

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    %w[ batch importer closed_task_watcher ].each { require ROOT.join("batches/app/models/batches/#{it}.rb") }
    create_batches_table
    @batches = Extension.create!(name: "batches", version: "1.0.0")
  end

  teardown do
    Brain::Extensions.registry = @official
    Levain.send(:remove_const, :Probe) if Levain.const_defined?(:Probe, false)
    ActiveRecord::Base.connection.drop_table(:batches_batches, if_exists: true)
    Batches::Batch.reset_column_information
  end

  test "turns batches on, then writes its Brain 2 records as an import" do
    turned_on = acting_as(:owner) { import [ baked("Fornada de pão de queijo"), baked("Fornada de baguete", seq: 2) ] }

    assert_equal %w[ batches ], turned_on
    assert @batches.reload.enabled
    assert_equal [ "Fornada de pão de queijo", "Fornada de baguete" ], Batches::Batch.order(:id).pluck(:title)
    assert_equal [ "extension_enabled", "batch_baked", "batch_baked" ], import_events.map(&:action)
    assert import_events.all? { [ it.actor_kind, it.actor_name ] == [ "import", "brain2_import" ] }
    assert_equal [ "sistema", "declarado", "declarado" ], import_events.map(&:prov)
    assert_equal "BATCH-0001", import_events.second.code
  end

  test "hands the entry frozen records in Brain 2's field order, with unknown keys only inside data" do
    received = []
    with_entry(->(records) { received.concat(records) })
    record = baked("Fornada de brioche").merge("extra" => "descartado", "data" => { "title" => "Fornada de brioche", "novo" => { "forno" => [ 2 ] } })

    acting_as(:owner) { Brain::Extensions.import("levain", [ record ], by: "brain2_import") }

    record = received.sole
    assert_instance_of Brain::Extensions::ImportRecord, record
    assert_equal %i[ seq ts type id date actor by prov source data ], Brain::Extensions::ImportRecord.members
    assert_equal [ 1, "batch.baked", "declarado", nil ], [ record.seq, record.type, record.prov, record.source ]
    assert_equal({ "title" => "Fornada de brioche", "novo" => { "forno" => [ 2 ] } }, record.data)
    assert_not_respond_to record, :extra
    assert record.frozen? && record.type.frozen? && record.data.frozen? && record.data["novo"]["forno"].frozen?
    assert_raises(FrozenError) { record.data["novo"]["forno"] << 3 }
  end

  test "keeps line and paragraph separators in the records' data" do
    title = "Fornada\u2028de pão\u2029de queijo\u0085às 5h"
    received = []
    with_entry(->(records) { received.concat(records) })

    acting_as(:owner) { Brain::Extensions.import("levain", [ baked(title) ], by: "brain2_import") }
    acting_as(:owner) { import [ baked(title) ] }

    assert_equal title, received.sole.data["title"]
    assert_equal title, Batches::Batch.sole.title
    assert_equal title, import_events.find { it.action == "batch_baked" }.particulars["title"]
  end

  test "imports from every presence that is someone" do
    %i[ owner agent relay system ].each_with_index do |who, index|
      acting_as(who) { import [ baked("Fornada #{who}", seq: index + 1, prov: "observado") ] }

      event = Event.where(action: "batch_baked").order(:id).last
      assert_equal [ PRESENCE_CASES[who][:presence], PRESENCE_CASES[who][:quote], "import", "brain2_import" ],
        [ event.presence, event.quote, event.actor_kind, event.actor_name ], who
    end
    assert_equal 4, Batches::Batch.count
  end

  test "refuses an unattended import, and writes nothing" do
    assert_nothing_written do
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { import [ baked("Fornada da madrugada") ] } }
    end
  end

  test "refuses a record of a type the entry does not accept, and writes nothing" do
    discarded = baked("Fornada queimada").merge("type" => "batch.discarded")

    assert_nothing_written do
      error = assert_refused(:import_type_undeclared) { acting_as(:owner) { import [ baked("Fornada boa"), discarded ] } }
      assert_match "batch.discarded", error.message
    end
  end

  test "undoes the whole import when the entry fails" do
    assert_nothing_written do
      assert_raises(ActiveRecord::NotNullViolation) { acting_as(:owner) { import [ baked("Fornada boa"), baked(nil, seq: 2) ] } }
    end
  end

  test "runs in the caller's transaction" do
    assert_nothing_written do
      ApplicationRecord.transaction do
        acting_as(:owner) { import [ baked("Fornada boa") ] }
        raise ActiveRecord::Rollback
      end
    end
  end

  test "refuses an extension that is unknown, has no import entry, or is not installed" do
    assert_refused(:import_entry_missing) { acting_as(:owner) { Brain::Extensions.import("loaves", [ baked("x") ], by: "brain2_import") } }
    assert_refused(:import_entry_missing) { acting_as(:owner) { Brain::Extensions.import("caderno", [ baked("x") ], by: "brain2_import") } }

    @batches.destroy!
    assert_refused(:import_entry_missing) { acting_as(:owner) { import [ baked("Fornada boa") ] } }
    assert_empty Batches::Batch.all
  end

  test "turns nothing on when there is nothing to import" do
    assert_nothing_written do
      assert_equal [], acting_as(:owner) { import [] }
    end
  end

  test "catches batches up on what it missed once the import commits" do
    @batches.update!(enabled: true)
    acting_as(:owner) { @batches.turn_off }
    acting_as(:owner) { tasks(:forno).close(how: "forno conferido") }
    Batches::ClosedTaskWatcher.heard.clear

    acting_as(:owner) { import [ baked("Fornada boa") ] }

    assert_equal [ "TASK-0901" ], Batches::ClosedTaskWatcher.heard
  end

  private
    def import(records)
      Brain::Extensions.import("batches", records, by: "brain2_import")
    end

    def baked(title, seq: 1, prov: "declarado")
      { "seq" => seq, "ts" => "2026-12-14T05:00:00-03:00", "type" => "batch.baked", "date" => "2026-12-14", "actor" => "heitor-demo",
        "by" => "owner", "prov" => prov, "data" => { "title" => title } }
    end

    # Registers an import entry for `batch.baked`, as the test-only extension `levain`, and installs it.
    def with_entry(handler)
      Levain.const_set(:Probe, handler)
      manifest = Brain::Extensions::Manifest.parse("name" => "levain", "version" => "1.0.0", "requires_brain" => ">=3.0 <4")
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).import_entry :levain, to: "Levain::Probe", types: %w[ batch.baked ]
      Extension.create!(name: "levain", version: "1.0.0")
    end

    def import_events
      Event.where(actor_kind: "import").order(:id)
    end

    def assert_nothing_written(&)
      assert_no_difference -> { Event.count } do
        assert_no_difference -> { Batches::Batch.count }, &
      end
      assert_not @batches.reload.enabled
    end

    def assert_refused(reason, &)
      error = assert_raises(Brain::Extensions::Refused, &)
      assert_equal reason, error.reason
      assert_no_match(/translation missing/i, error.message)
      error
    end

    def create_batches_table
      ActiveRecord::Base.connection.create_table(:batches_batches, if_not_exists: true) do |t|
        t.string :code, null: false
        t.string :title, null: false
        t.timestamps
      end
      Batches::Batch.reset_column_information
    end
end
