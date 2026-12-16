require "test_helper"

# An extension's records read from their table by name (spec/11 §3): while it is off nothing of it runs, yet its page
# and an exact code still say what waits for it.
class Extension::RecordTableTest < ActiveSupport::TestCase
  include TestExtension

  test "names the table each record type's model keeps, for every record type loaded" do
    types = Brain::Extensions.registry.entries(:record_type)

    assert_equal %w[ batches opportunities processes ], types.map(&:extension).sort
    types.each { assert_equal it.attributes[:model].constantize.table_name, Extension::RecordTable.new(it).name, it.key }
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
end
