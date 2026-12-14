class CreateClosures < ActiveRecord::Migration[8.1]
  def change
    create_table :closures do |t|
      t.references :task, null: false, foreign_key: true, index: { unique: true }
      t.text :how, null: false
      t.text :outcome
      t.date :closed_on, null: false
      t.timestamps

      t.index :closed_on
    end
  end
end
