# A declarative extension's records (P7-01a, spec/11 §7, spec/02 §7): one table for every such extension, since none of
# them brings a migration of its own (R1). A row names its `extension` and, inside it, its `record_type` (never `type`,
# which is single-table inheritance's); its `code` is of the extension's prefix; the `document` is what the extension's
# schema validated, at that `schema_version`, its links to other records by code inside it; and the `state` is where it
# stands, for a type that declares a state machine.
#
# `extension` is a name and no foreign key: a removal "deletes only the installed row. Records stay" (spec/11 §5, R14),
# so a record outlives its extension's row. Beyond the count a restore's gate makes of the table, nothing reads it until
# P7-01c.
class CreateExtensionRecords < ActiveRecord::Migration[8.1]
  def change
    create_table :extension_records do |t|
      t.string :extension, null: false
      t.string :record_type, null: false
      t.string :code, null: false
      t.integer :schema_version, null: false
      t.json :document, null: false
      t.string :state

      t.timestamps

      t.index :code, unique: true
      t.index [ :extension, :record_type ]
      t.index [ :extension, :state ]
      t.check_constraint "json_valid(document)", name: "extension_records_document_json"
    end
  end
end
