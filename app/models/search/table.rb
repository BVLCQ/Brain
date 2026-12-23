# The search's two tables, as db/schema.rb has them. All they hold is made from the records, so what is missing of them is made
# again whole. A page of the file that is damaged stays so: SQLite cannot even drop the table it is in.
module Search::Table
  NAMES = %w[ search_records search_records_fts ].freeze
  PARTS = %w[ data idx content docsize config ].map { "search_records_fts_#{it}" }.freeze

  # Empty, in one short transaction; Search.repair then writes the entries.
  def self.make_again
    connection = ApplicationRecord.connection

    ApplicationRecord.transaction do
      # Without its settings SQLite does not open the table, not even to drop it.
      connection.execute("CREATE TABLE IF NOT EXISTS search_records_fts_config(k PRIMARY KEY, v) WITHOUT ROWID")
      connection.execute("INSERT OR REPLACE INTO search_records_fts_config VALUES('version', 4)")
      [ "search_records_fts", *PARTS, "search_records" ].each { connection.drop_table(it, if_exists: true) }

      connection.create_table(:search_records) do |t|
        t.string :searchable_type, null: false
        t.string :searchable_id, null: false
        t.index %i[ searchable_type searchable_id ], unique: true
      end
      connection.create_virtual_table(:search_records_fts, :fts5, [ "code", "title", "content", "tokenize='unicode61 remove_diacritics 2'" ])
    end
  end
end
