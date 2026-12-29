# The owner's phones (P8-13, N-14, ADR-0035 items 6, 7 and 10), and which one an event was done from. A row is born `pareando`,
# with the digest of a code good for two minutes; it is a device once he authorises it at the computer (`autorizado`), and it stays
# when he takes its access away (`retirado`), so the past keeps its name. One pairing at a time, and one phone for each session.
# Neither a code nor a session is here, only its digest. Nothing fills the table, or `events.device_id`, until P8-14 and P8-15.
class CreateDevices < ActiveRecord::Migration[8.1]
  def up
    create_table :devices do |t|
      t.string :status, null: false, default: "pareando"
      t.string :name
      t.string :kind
      t.string :code_digest
      t.datetime :code_ends_at
      t.integer :code_tries, null: false, default: 0
      t.string :session_digest
      t.datetime :session_ends_at
      t.datetime :last_used_at
      t.datetime :taken_away_at

      t.timestamps

      t.index :session_digest, unique: true, where: "session_digest IS NOT NULL"
      t.index :status, unique: true, where: "status = 'pareando'", name: "index_devices_on_the_pairing_one"

      t.check_constraint "status IN ('pareando', 'autorizado', 'retirado')", name: "devices_status"
      t.check_constraint "(status = 'pareando') = (code_digest IS NOT NULL) AND (code_digest IS NULL) = (code_ends_at IS NULL)", name: "devices_code_while_pairing"
      t.check_constraint "status = 'pareando' OR (name IS NOT NULL AND kind IS NOT NULL)", name: "devices_named"
      t.check_constraint "status <> 'autorizado' OR (session_digest IS NOT NULL AND session_ends_at IS NOT NULL)", name: "devices_session_ends"
      t.check_constraint "(status = 'retirado') = (taken_away_at IS NOT NULL)", name: "devices_taken_away"
    end

    # In SQLite's own words, as `add_reference` with a foreign key builds the table again: every event copied, and the triggers
    # that keep history as it is (ADR-0001) gone. This writes no row.
    execute "ALTER TABLE events ADD COLUMN device_id integer REFERENCES devices (id)"
    add_index :events, :device_id
  end

  # Here the table has to be built again, so its triggers are put back as they were.
  def down
    triggers = select_values("SELECT sql FROM sqlite_schema WHERE type = 'trigger' AND tbl_name = 'events' ORDER BY name")
    remove_reference :events, :device, foreign_key: true
    triggers.each { execute it }
    drop_table :devices
  end
end
