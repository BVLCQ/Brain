class CreateProjects < ActiveRecord::Migration[8.1]
  def change
    create_table :projects do |t|
      t.string :code, null: false
      t.references :goal, null: false, foreign_key: true
      t.string :title, null: false
      t.string :status, null: false, default: "ativo"
      t.references :owner, foreign_key: { to_table: :people }
      t.timestamps

      t.index :code, unique: true
    end
  end
end
