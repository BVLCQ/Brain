class CreateTasks < ActiveRecord::Migration[8.1]
  def change
    create_table :tasks do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.string :list, null: false, default: "mine"
      t.references :owner, null: false, foreign_key: { to_table: :people }
      t.string :status, null: false, default: "aberta"
      t.string :priority, null: false, default: "normal"
      t.date :due_on
      t.boolean :due_suggested, null: false, default: false
      t.text :due_reason
      t.integer :effort_minutes
      t.boolean :parked, null: false, default: false
      t.text :drop_reason
      t.string :link
      t.string :origin
      t.string :prov
      t.string :source
      t.date :opened_on, null: false
      t.timestamps

      t.index :code, unique: true
      t.index [ :status, :list ]
      t.index :due_on
    end
  end
end
