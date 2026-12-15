class CreateArtifactPeople < ActiveRecord::Migration[8.1]
  def change
    create_table :artifact_people do |t|
      t.references :artifact, null: false, foreign_key: true, index: false
      t.references :person, null: false, foreign_key: true
      t.timestamps

      t.index [ :artifact_id, :person_id ], unique: true
    end
  end
end
