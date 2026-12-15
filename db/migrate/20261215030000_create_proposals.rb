class CreateProposals < ActiveRecord::Migration[8.1]
  def change
    create_table :proposals do |t|
      t.string :code, null: false
      t.string :kind, null: false
      t.text :summary, null: false
      t.references :target, foreign_key: { to_table: :tasks }
      t.references :into, foreign_key: { to_table: :tasks }
      t.string :target_code
      t.text :evidence
      t.string :status, null: false, default: "aberta"
      t.text :reason
      t.string :issue_title
      t.text :issue_body
      t.date :proposed_on, null: false
      t.date :closed_on
      t.string :prov
      t.string :source
      t.timestamps

      t.index :code, unique: true
      t.index :status
      # The duplicate and the task that stays are two tasks: the model refuses one task twice, and so does the database.
      t.check_constraint "target_id <> into_id", name: "proposals_target_not_into"
    end
  end
end
