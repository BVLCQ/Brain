class CreateWins < ActiveRecord::Migration[8.1]
  def change
    create_table :wins do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.date :delivered_on, null: false
      # A task now; a deliverable or a project once Planning (P1-13) adds them. Polymorphic, so no foreign key.
      t.references :ref, polymorphic: true
      t.text :result
      t.text :evidence
      t.text :impact
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :delivered_on
    end
  end
end
