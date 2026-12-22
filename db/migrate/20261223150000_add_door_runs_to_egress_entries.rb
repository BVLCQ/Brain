# The egress register's door-run rows (P6-01c, ADR-0007, spec/01 §7): what left, when, through which door, on which
# agent, with which tools, under which approval and whose yes — written before the agent starts, the attempt naming
# its row. `host` becomes nullable: a door run names no host (Brain opened no connection; the connector's traffic
# belongs to the agent), and every `Outbound` row keeps one. Rolling a live register back is not a path Brain takes:
# the door-run rows a rollback meets keep the restored constraint from holding.
class AddDoorRunsToEgressEntries < ActiveRecord::Migration[8.1]
  def change
    change_column_null :egress_entries, :host, true
    add_column :egress_entries, :door, :string
    add_column :egress_entries, :kind, :string
    add_column :egress_entries, :payload_digest, :string
    add_column :egress_entries, :presence, :string
    add_column :egress_entries, :tools, :json, default: [], null: false
    add_reference :egress_entries, :harness, foreign_key: true
    add_reference :egress_entries, :approval, foreign_key: true
    add_index :egress_entries, :door
    add_reference :doors_attempts, :egress_entry, foreign_key: true
  end
end
