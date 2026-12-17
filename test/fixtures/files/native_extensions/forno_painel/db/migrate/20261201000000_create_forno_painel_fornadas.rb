class CreateFornoPainelFornadas < ActiveRecord::Migration[8.1]
  def change
    create_table :forno_painel_fornadas do |t|
      t.string :title, null: false
      t.timestamps
    end
  end
end
