class CreateDecisions < ActiveRecord::Migration[8.1]
  def change
    create_table :decisions do |t|
      t.string :code, null: false
      t.string :title, null: false
      t.date :decided_on, null: false
      t.text :context
      t.text :rationale
      t.references :superseded_by, foreign_key: { to_table: :decisions }
      t.date :superseded_on
      t.text :supersede_reason
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :decided_on
      # A decision never supersedes itself: the model refuses it, and so does the database. Longer cycles are the
      # model's to refuse (Decision::Supersedable).
      t.check_constraint "superseded_by_id <> id", name: "decisions_not_superseded_by_self"
    end
  end
end
