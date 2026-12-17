class BreakFornoMigraEstufas < ActiveRecord::Migration[8.1]
  def up
    add_column :forno_migra_estufas, :temperatura, :integer
    raise "a estufa esquentou demais"
  end
end
