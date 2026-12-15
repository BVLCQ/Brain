class CreateDocLinks < ActiveRecord::Migration[8.1]
  def change
    # The target is held by its code (`PROC-0091`, `OPP-0012`): it belongs to an extension, which owns its table.
    create_table :doc_links do |t|
      t.string :target_code, null: false
      t.string :kind, null: false
      t.string :ref, null: false
      t.string :title
      t.boolean :watch, null: false, default: false
      t.references :watched_source, foreign_key: { to_table: :sources }
      t.date :linked_on, null: false
      t.timestamps

      t.index [ :target_code, :ref ], unique: true
    end
  end
end
