class CreateProfiles < ActiveRecord::Migration[8.1]
  def change
    create_table :profiles do |t|
      t.string :name, null: false
      t.string :role
      t.string :email
      t.text :about
      t.timestamps
    end
  end
end
