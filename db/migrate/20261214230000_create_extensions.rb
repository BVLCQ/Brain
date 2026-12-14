class CreateExtensions < ActiveRecord::Migration[8.1]
  def change
    create_table :extensions do |t|
      t.string :name, null: false
      t.string :kind, null: false, default: "official"
      t.string :source
      t.string :version, null: false
      t.string :pinned_commit
      t.string :content_digest
      t.boolean :enabled, null: false, default: false
      t.json :saved_state, null: false, default: {}
      t.text :last_error
      t.timestamps

      t.index :name, unique: true
    end
  end
end
