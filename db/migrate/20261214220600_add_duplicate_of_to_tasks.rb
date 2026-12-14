class AddDuplicateOfToTasks < ActiveRecord::Migration[8.1]
  def change
    add_reference :tasks, :duplicate_of, foreign_key: { to_table: :tasks }
  end
end
