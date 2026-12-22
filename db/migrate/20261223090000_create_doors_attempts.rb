# The door run's record (P6-01b, spec/06 §2, ADR-0007): one immutable row per run of a door through the agent — the
# first and each retry — written when the agent has answered. It holds what the owner needs to trust the run: the
# door, the payload's `kind` and `payload_digest` (the approval's: the prompt is built from the approved payload
# alone), the approval and the agent (`harness`) it ran under, the `tools` the agent was allowed, the voice that ran
# it (`presence`, `actor_kind`, `actor_name`), the agent's own `report` as data (never markup), the harness's
# `denials` (each refused tool, as data), the read-back's comparison (`read_back`: expected and found sizes, each
# text's digest — never the text), the verdict (`status`: ok or falhou) with Brain's words (`message`), and the
# attempt it retries (`retry_of_id`, unique: an attempt is retried once, so a double press starts one run). A row is
# never changed once written. No content of the payload is here: the approval holds its digest, the door's own
# record holds the content.
class CreateDoorsAttempts < ActiveRecord::Migration[8.1]
  def change
    create_table :doors_attempts do |t|
      t.string :door, null: false
      t.string :kind, null: false
      t.string :payload_digest, null: false
      # Null for a door that runs under a standing approval (J-05, P6-06); every other door's run has one.
      t.references :approval, foreign_key: true
      t.references :harness, null: false, foreign_key: true
      t.json :tools, null: false, default: []
      t.string :presence, null: false
      t.string :actor_kind
      t.string :actor_name
      t.string :session
      t.json :report, null: false, default: {}
      t.json :denials, null: false, default: []
      t.json :read_back, null: false, default: {}
      t.string :status, null: false
      t.string :message
      t.references :retry_of, foreign_key: { to_table: :doors_attempts }, index: { unique: true }
      t.datetime :created_at, null: false

      t.index [ :door, :created_at ], name: "index_doors_attempts_on_door_and_created_at"
    end
  end
end
