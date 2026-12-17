class CreateFornoMigraEstufas < ActiveRecord::Migration[8.1]
  def change
    create_table :forno_migra_estufas do |t|
      t.string :title, null: false
    end
  end
end
