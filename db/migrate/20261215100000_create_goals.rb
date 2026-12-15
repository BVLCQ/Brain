class CreateGoals < ActiveRecord::Migration[8.1]
  def change
    create_table :goals do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.string :status, null: false, default: "ativo"
      t.date :horizon_on
      t.text :why
      t.string :export_folder
      t.timestamps

      t.index :code, unique: true
    end
  end
end
