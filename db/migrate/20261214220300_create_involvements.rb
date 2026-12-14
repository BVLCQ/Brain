class CreateInvolvements < ActiveRecord::Migration[8.1]
  def change
    create_table :involvements do |t|
      t.references :task, null: false, foreign_key: true, index: false
      t.references :person, null: false, foreign_key: true
      t.timestamps

      t.index [ :task_id, :person_id ], unique: true
    end
  end
end
