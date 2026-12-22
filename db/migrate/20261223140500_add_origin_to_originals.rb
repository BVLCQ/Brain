# The origin of each original (E-16, P3-12): how it came into Brain — sent by the owner (`enviado`, everything until
# now), copied by the drop (`copiado`), moved by the drop (`movido`), or a snapshot an agent saved (`instantaneo`,
# P4-06). A snapshot always carries a `key`; nothing else does, so the backfill is those rows. The drop records its
# origin at capture, and the column never changes afterwards (`attr_readonly`).
class AddOriginToOriginals < ActiveRecord::Migration[8.1]
  def up
    add_column :originals, :origin, :string, null: false, default: "enviado"
    # Backfill in bulk: a data migration, not a domain write (C-06 holds for the app's code, not the schema's).
    say_with_time "backfilling snapshots' origin" do
      connection.update("UPDATE originals SET origin = 'instantaneo' WHERE key IS NOT NULL")
    end
  end

  def down
    remove_column :originals, :origin
  end
end
