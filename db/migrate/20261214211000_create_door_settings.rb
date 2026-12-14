class CreateDoorSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :door_settings do |t|
      t.string :door, null: false
      t.boolean :enabled, null: false, default: false
      t.json :destinations, null: false, default: []
      t.timestamps

      t.index :door, unique: true
    end
  end
end
