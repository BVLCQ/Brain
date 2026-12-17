# Live jobs (E-12, U3, spec/02 §4): a run of a kind of job, its steps in order, each with its state and message, and the
# voice of whoever started it, which the job speaks with while it runs the steps (ADR-0003). `arguments` is the
# resumable action: with the kind, all a job needs to take the run up again at its first unfinished step.
class CreateRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :runs do |t|
      t.string :kind, null: false
      t.string :status, null: false, default: "na-fila"
      t.json :arguments, null: false, default: {}
      t.integer :attempts, null: false, default: 1
      t.string :presence, null: false
      t.string :actor_kind, null: false
      t.string :actor_name
      t.text :quote
      t.datetime :finished_at
      t.timestamps

      t.index :status
      t.index [ :kind, :created_at ]
    end

    create_table :run_steps do |t|
      t.references :run, null: false, foreign_key: true, index: false
      t.integer :position, null: false
      t.string :key, null: false
      t.string :label, null: false
      t.string :state, null: false, default: "a-fazer"
      t.text :message
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps

      t.index [ :run_id, :position ], unique: true
      t.index [ :run_id, :key ], unique: true
    end
  end
end
