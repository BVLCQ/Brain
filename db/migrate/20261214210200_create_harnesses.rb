class CreateHarnesses < ActiveRecord::Migration[8.1]
  def change
    create_table :harnesses do |t|
      t.string :slug, null: false
      t.string :name, null: false
      t.string :agent_kind, null: false
      t.boolean :mcp_registered, null: false, default: false
      t.boolean :cli_installed, null: false, default: false
      t.boolean :hook_installed, null: false, default: false
      t.datetime :last_seen_at
      t.timestamps

      t.index :slug, unique: true
    end
  end
end
