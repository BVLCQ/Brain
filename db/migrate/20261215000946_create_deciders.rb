class CreateDeciders < ActiveRecord::Migration[8.1]
  def change
    create_table :deciders do |t|
      t.references :decision, null: false, foreign_key: true, index: false
      t.references :person, null: false, foreign_key: true
      t.timestamps

      t.index [ :decision_id, :person_id ], unique: true
    end
  end
end
