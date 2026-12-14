class CreateMemorySetups < ActiveRecord::Migration[8.1]
  def change
    create_table :memory_setups do |t|
      t.string :mode, null: false, default: "embed"
      t.json :providers, null: false, default: {}
      t.json :models, null: false, default: {}
      t.json :consents, null: false, default: {}
      t.timestamps
    end
  end
end
