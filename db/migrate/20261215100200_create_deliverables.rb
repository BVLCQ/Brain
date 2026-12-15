class CreateDeliverables < ActiveRecord::Migration[8.1]
  def change
    create_table :deliverables do |t|
      t.string :code, null: false
      t.references :project, null: false, foreign_key: true
      t.string :title, null: false
      t.date :due_on
      t.integer :weight, null: false, default: 1
      t.string :state, null: false, default: "nao-iniciado"
      t.date :done_on
      t.timestamps

      t.index :code, unique: true
      t.index :due_on
      # Progress divides by the weights: a weight under 1 is refused by the model and by the database.
      t.check_constraint "weight >= 1", name: "deliverables_weight_positive"
    end
  end
end
