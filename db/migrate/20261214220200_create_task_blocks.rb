class CreateTaskBlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :task_blocks do |t|
      t.references :blocker, null: false, foreign_key: { to_table: :tasks }
      t.references :blocked, null: false, foreign_key: { to_table: :tasks }, index: false
      t.timestamps

      t.index [ :blocked_id, :blocker_id ], unique: true
      # A task never blocks itself: the model refuses it, and so does the database.
      t.check_constraint "blocker_id <> blocked_id", name: "task_blocks_not_self"
    end
  end
end
