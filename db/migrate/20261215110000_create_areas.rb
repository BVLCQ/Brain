class CreateAreas < ActiveRecord::Migration[8.1]
  def change
    # An area is known by its slug, the code processes and opportunities keep (K-02, spec/02 §1).
    create_table :areas do |t|
      t.string :slug, null: false
      t.string :name, null: false
      t.json :aliases, null: false, default: []
      t.text :note
      t.timestamps

      t.index :slug, unique: true
    end
  end
end
