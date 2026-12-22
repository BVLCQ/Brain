# The probe's rows (P6-01a, spec/06 §4, ADR-0007, the P0-07 report): one row per probe of a connection — what the
# agent's connector answered, stored as data, never as markup. `connection` is the extension whose connector the probe
# reads (`google`); `status` is ok or falhou; `tools` is the answer, each tool with the inputs its declaration names —
# what the availability and the capabilities read, never the connector's name. A row is never changed once written.
class CreateConnectionsProbes < ActiveRecord::Migration[8.1]
  def change
    create_table :connections_probes do |t|
      t.string :connection, null: false
      t.string :status, null: false
      t.json :tools, default: [], null: false
      t.string :message

      t.timestamps

      t.index [ :connection, :created_at ], name: "index_connections_probes_on_connection_and_created_at"
    end
  end
end
