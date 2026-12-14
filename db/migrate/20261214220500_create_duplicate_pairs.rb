class CreateDuplicatePairs < ActiveRecord::Migration[8.1]
  def change
    create_table :duplicate_pairs do |t|
      t.references :task, null: false, foreign_key: true, index: false
      t.references :other, null: false, foreign_key: { to_table: :tasks }
      t.text :reason, null: false
      t.timestamps

      t.index [ :task_id, :other_id ], unique: true
      # A task is never judged against itself: the model refuses it, and so does the database.
      t.check_constraint "task_id <> other_id", name: "duplicate_pairs_not_self"
    end
  end
end
