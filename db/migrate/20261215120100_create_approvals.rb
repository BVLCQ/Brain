class CreateApprovals < ActiveRecord::Migration[8.1]
  def change
    create_table :approvals do |t|
      # What was approved: a proposal, a plan change, a door's payload. Polymorphic, so no foreign key.
      t.references :approvable, polymorphic: true, null: false
      t.string :presence, null: false
      t.string :via, null: false
      t.text :quote
      t.string :payload_digest
      t.datetime :withdrawn_at
      t.timestamps
    end
  end
end
