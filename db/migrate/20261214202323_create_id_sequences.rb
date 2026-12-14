class CreateIdSequences < ActiveRecord::Migration[8.1]
  def change
    create_table :id_sequences do |t|
      t.string :prefix, null: false
      t.integer :last_number, null: false, default: 0
      t.timestamps

      t.index :prefix, unique: true
    end
  end
end
