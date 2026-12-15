class CreateArtifacts < ActiveRecord::Migration[8.1]
  def change
    create_table :artifacts do |t|
      # One artifact per original: the pipeline skips an original that has one (spec/02 §4, idempotency).
      t.references :original, null: false, foreign_key: true, index: { unique: true }
      t.string :kind, null: false
      t.string :title, null: false
      t.text :summary
      t.date :occurred_on
      # Plan nodes by code until P1-13 brings Project and Deliverable; P1-13 turns these into references.
      t.json :project_codes, null: false, default: []
      t.string :deliverable_code
      t.string :prov
      t.string :source
      t.timestamps

      t.index :deliverable_code
    end
  end
end
