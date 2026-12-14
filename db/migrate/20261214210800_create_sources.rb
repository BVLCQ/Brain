class CreateSources < ActiveRecord::Migration[8.1]
  def change
    create_table :sources do |t|
      t.string :kind, null: false
      t.string :key, null: false
      t.string :window
      t.boolean :enabled, null: false, default: true
      t.json :read_tools, null: false, default: []
      t.datetime :last_pulled_at
      t.integer :consecutive_failures, null: false, default: 0
      t.text :last_error
      t.timestamps

      t.index [ :kind, :key ], unique: true
    end
  end
end
