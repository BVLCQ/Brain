class CreateProgressDeclarations < ActiveRecord::Migration[8.1]
  def change
    create_table :progress_declarations do |t|
      t.references :node, polymorphic: true, null: false
      t.integer :pct, null: false
      t.text :note
      t.date :declared_on, null: false
      t.timestamps

      t.check_constraint "pct BETWEEN 0 AND 100", name: "progress_declarations_pct_range"
    end
  end
end
