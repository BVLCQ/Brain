# The search index (spec/02 §5): a table for the document keys and an FTS5 table for the text, as the sqlite adapter of
# rails-active_search builds them. unicode61 with remove_diacritics 2 folds accents on both sides, so `acucar` finds
# "açúcar", as Brain 2's index.py did. The adapter takes the tokenizer as the table's last argument.
class CreateSearchRecords < ActiveRecord::Migration[8.1]
  def change
    create_table :search_records do |t|
      t.string :searchable_type, null: false
      t.string :searchable_id, null: false

      t.index [ :searchable_type, :searchable_id ], unique: true
    end

    create_virtual_table :search_records_fts, :fts5, [ :code, :title, :content, "tokenize='unicode61 remove_diacritics 2'" ]
  end
end
