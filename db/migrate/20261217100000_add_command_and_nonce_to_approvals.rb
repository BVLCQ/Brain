class AddCommandAndNonceToApprovals < ActiveRecord::Migration[8.1]
  def change
    # The command an approval was given through, and the one-time ticket the owner's gate dialog carried (P3-04). A
    # ticket approves once, so its nonce is unique; a relayed approval and an approval given outside a command have
    # none, and SQLite lets any number of rows leave a unique column null.
    add_column :approvals, :command, :string
    add_column :approvals, :nonce, :string
    add_index :approvals, :nonce, unique: true
  end
end
