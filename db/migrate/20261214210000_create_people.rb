class CreatePeople < ActiveRecord::Migration[8.1]
  def change
    create_table :people do |t|
      t.string :slug, null: false
      t.string :name, null: false
      t.string :role
      t.string :relation
      t.string :email
      t.boolean :owner, null: false, default: false
      t.references :merged_into, foreign_key: { to_table: :people }
      t.date :last_interaction_on
      t.timestamps

      t.index :slug, unique: true
      # Exactly one owner (spec/02 §4): the model refuses a second, and so does the database.
      t.index :owner, unique: true, where: "owner"
    end
  end
end
