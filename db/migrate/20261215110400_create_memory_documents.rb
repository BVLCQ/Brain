class CreateMemoryDocuments < ActiveRecord::Migration[8.1]
  def change
    # What Brain last handed a memory bank, per document (spec/05 §2): derived bookkeeping, never a fact. The document
    # is held by its code, so a removed record's row stays until sync forgets it from the bank.
    create_table :memory_documents do |t|
      t.string :bank, null: false
      t.string :document_id, null: false
      t.string :signature, null: false
      t.string :state, null: false, default: "queued"
      t.string :operation_id
      t.integer :attempts, null: false, default: 0
      t.datetime :retry_at
      t.text :last_error
      t.datetime :stored_at
      t.timestamps

      t.index [ :bank, :document_id ], unique: true
      t.index [ :state, :retry_at ]
    end
  end
end
