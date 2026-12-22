require "test_helper"
require Rails.root.join("db/migrate/20261223140500_add_origin_to_originals")

# The originals.origin column (E-16, P3-12): `null: false` with the default `enviado`, and the migration's own
# backfill — a snapshot always carries a `key`, nothing else does, so exactly those rows become `instantaneo` —
# proven on a rolled-back-then-migrated copy of the table.
class Original::OriginMigrationTest < ActiveSupport::TestCase
  test "the column is null: false with the default enviado" do
    column = Original.connection.columns(:originals).select { it.name == "origin" }.sole

    assert_not column.null, "origin is null: false"
    assert_equal "enviado", column.default
  end

  test "the backfill marks the snapshots instantaneo on a rolled-back-then-migrated copy" do
    connection = Original.connection
    connection.remove_column(:originals, :origin) # the migration's own down, taking the copy to its pre-state
    Original.reset_column_information

    AddOriginToOriginals.migrate(:up)
    Original.reset_column_information

    assert_equal "instantaneo", originals(:slack_forno).reload.origin,
      "a snapshot (the row with a key) is backfilled"
    assert_equal "enviado", originals(:manual_forno).reload.origin,
      "everything else keeps the default"
  end
end
