class CreatePreferences < ActiveRecord::Migration[8.1]
  def change
    create_table :preferences do |t|
      t.string :theme, null: false, default: "auto"
      t.json :export_defaults, null: false, default: {}
      t.timestamps
    end
  end
end
