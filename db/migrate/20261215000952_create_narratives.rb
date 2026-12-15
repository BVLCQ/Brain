class CreateNarratives < ActiveRecord::Migration[8.1]
  def change
    create_table :narratives do |t|
      t.string :kind, null: false
      t.date :written_on, null: false
      t.text :body, null: false
      t.timestamps

      t.index [ :kind, :written_on ]
    end
  end
end
