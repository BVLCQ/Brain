class CreateEvidences < ActiveRecord::Migration[8.1]
  def change
    create_table :evidences do |t|
      # ADR-0003's hard signals: tracker_done, pr_merged, meeting_happened, owner_said.
      t.string :kind, null: false
      # The snapshot or transcript it was read from; a merged PR may come from local git instead (details).
      t.references :original, foreign_key: true
      t.text :quote
      t.json :details, null: false, default: {}
      t.datetime :created_at, null: false

      t.index :kind
    end
  end
end
