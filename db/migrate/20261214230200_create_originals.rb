class CreateOriginals < ActiveRecord::Migration[8.1]
  def change
    create_table :originals do |t|
      t.string :code, null: false
      t.string :kind, null: false
      t.string :status, null: false, default: "inbox"
      t.text :discard_reason
      t.datetime :captured_at, null: false
      t.string :sha256, null: false
      t.string :key
      t.string :content_hash
      t.boolean :reference, null: false, default: false
      t.text :extracted_text
      t.timestamps

      t.index :code, unique: true
      # The same bytes are one original (E-16, ADR-0006 §3): the model links to it, and the database refuses a second.
      t.index :sha256, unique: true
      t.index [ :key, :id ]
      t.index [ :status, :captured_at ]
      # A discarded original says why: the model refuses it without a reason, and so does the database.
      t.check_constraint "status <> 'descartado' OR discard_reason IS NOT NULL", name: "originals_discard_reason"
    end
  end
end
