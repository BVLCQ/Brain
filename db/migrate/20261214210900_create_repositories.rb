class CreateRepositories < ActiveRecord::Migration[8.1]
  def change
    create_table :repositories do |t|
      t.string :path, null: false
      t.string :last_commit_seen
      t.timestamps

      t.index :path, unique: true
    end
  end
end
