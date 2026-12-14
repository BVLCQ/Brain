class CreateTaskNotes < ActiveRecord::Migration[8.1]
  def change
    create_table :task_notes do |t|
      t.references :task, null: false, foreign_key: true
      t.text :body, null: false
      t.string :author, null: false
      t.timestamps
    end
  end
end
