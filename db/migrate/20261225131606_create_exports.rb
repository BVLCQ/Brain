# The export's record (P6-03a, spec/06 §4, spec/02:763, J-03): one row per export, coded `PUB-####`. It says what
# was exported and where to, never the export itself: the `kind` (the goal's report, the opportunity map; each
# registered by its owner), the record it was made from (`subject_code`; the map has none), the `formats` (Markdown
# and HTML) and the `destinations` (the local folder, a Drive folder) as data, the `status` (feito, aguardando the
# Drive leg, falhou), the `payload_digest` of the approval a Drive leg runs under, the `links` that leg leaves, the
# earlier export it replaced (`previous_id`, kept so Desfazer can restore it), and, for a Drive leg, its approval and
# its door attempt (`doors_attempts`). The files in the owner's folder are the content: no column holds them, a
# secret or a path outside the data folder (pitfall 58). Beyond the count a restore's gate makes of the table, nothing
# reads it until P6-03c.
class CreateExports < ActiveRecord::Migration[8.1]
  def change
    create_table :exports do |t|
      t.string :code, null: false
      t.string :kind, null: false
      t.string :subject_code
      t.json :formats, null: false
      t.json :destinations, null: false
      t.string :payload_digest, null: false
      t.string :status, null: false
      t.json :links
      t.references :previous, foreign_key: { to_table: :exports }
      t.references :approval, foreign_key: true
      t.references :attempt, foreign_key: { to_table: :doors_attempts }

      t.timestamps

      t.index :code, unique: true
      t.index :subject_code
    end
  end
end
