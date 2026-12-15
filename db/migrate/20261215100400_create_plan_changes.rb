class CreatePlanChanges < ActiveRecord::Migration[8.1]
  def change
    # The node is held by its code: a removed node's changes stay, and its code never comes back (C-04).
    create_table :plan_changes do |t|
      t.string :node_code, null: false
      t.string :kind, null: false
      t.text :diff, null: false
      t.text :reason, null: false
      t.text :evidence
      t.string :approval_presence, null: false
      t.text :approval_quote
      t.string :approval_actor
      t.date :changed_on, null: false
      t.timestamps

      t.index [ :node_code, :changed_on ]
    end
  end
end
