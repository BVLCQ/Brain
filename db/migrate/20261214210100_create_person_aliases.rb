class CreatePersonAliases < ActiveRecord::Migration[8.1]
  def change
    create_table :person_aliases do |t|
      t.references :person, null: false, foreign_key: true
      t.string :name, null: false
      t.string :folded_name, null: false
      t.timestamps

      t.index :folded_name
      t.index [ :person_id, :folded_name ], unique: true
    end
  end
end
