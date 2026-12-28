require "test_helper"

# An extension's records read from their table by name (spec/11 §3): while it is off nothing of it runs, yet its page
# and an exact code still say what waits for it.
class Extension::RecordTableTest < ActiveSupport::TestCase
  include TestExtension

  test "names the table each record type's model keeps, for every record type loaded" do
    types = Brain::Extensions.registry.entries(:record_type)

    assert_equal %w[ batches focus opportunities processes reports ], types.map(&:extension).sort
    types.each { assert_equal it.attributes[:model].constantize.table_name, Extension::RecordTable.new(it).name, it.key }
  end

  # What Active Record builds for an isolated engine's model, found without loading the model (nothing of an extension
  # runs while it is off, spec/11 §3): the engine's prefix and the class name alone, demodulized and pluralized.
  test "builds the table name as Active Record does, without loading the model" do
    {
      "Loaves::Batch" => "loaves_batches",
      "Loaves::Equipment" => "loaves_equipment",
      "Loaves::Person" => "loaves_people",
      "Loaves::Ovens::Rack" => "loaves_racks",
      "Brain2Import::Row" => "brain2_import_rows"
    }.each do |model, table|
      assert_not model.safe_constantize, "#{model} must not be loaded"
      assert_equal table, record_table(model:).name, model
    end
  end

  test "agrees with Active Record on an isolated engine's models, uncountable ones included" do
    probe = Module.new { def self.table_name_prefix = "table_probe_" }
    Object.const_set(:TableProbe, probe)
    %w[ Equipment Batch Person ].each { probe.const_set(it, Class.new(ApplicationRecord)) }

    %w[ TableProbe::Equipment TableProbe::Batch TableProbe::Person ].each do |model|
      assert_equal model.constantize.table_name, record_table(model:).name, model
    end
  ensure
    Object.send(:remove_const, :TableProbe) if Object.const_defined?(:TableProbe)
  end

  test "takes the table the record type declares, for an explicit table_name or an STI subclass" do
    assert_equal "batches_loaf_rows", record_table(model: "Batches::Loaf", table: "batches_loaf_rows").name
    assert_equal "batches_batches", record_table(model: "Batches::Sourdough", table: "batches_batches").name
  end

  test "says whether a code is there and counts the rows, and nothing for a table that is not there" do
    table = Extension::RecordTable.of("batches").sole

    assert table.holds?("BATCH-0001")
    assert_not table.holds?("BATCH-0404")
    assert_equal 2, table.count

    ActiveRecord::Base.connection.drop_table(:batches_batches)
    assert_not table.holds?("BATCH-0001")
    assert_equal 0, table.count
  end

  private
    def record_table(model:, table: nil)
      Extension::RecordTable.new(Brain::Extensions::Registry::Entry.new(point: :record_type, extension: "batches", key: "batch",
        attributes: { model:, prefix: "BATCH", table: }.compact))
    end
end
