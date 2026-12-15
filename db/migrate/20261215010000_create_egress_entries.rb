class CreateEgressEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :egress_entries do |t|
      t.string :purpose, null: false
      t.string :host, null: false
      t.string :classification, null: false
      t.boolean :allowed, null: false
      t.integer :bytes_out, null: false, default: 0
      t.string :payload_class, null: false
      t.datetime :created_at, null: false

      t.index :created_at
      t.index :purpose
    end
  end
end
