class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :events do |t|
      t.string :action, null: false
      t.references :eventable, polymorphic: true
      t.string :code
      t.string :actor_kind, null: false
      t.string :actor_name
      t.string :presence, null: false
      t.string :prov
      t.string :source
      t.text :quote
      t.date :occurred_on, null: false
      t.json :particulars, null: false, default: {}
      t.references :undoes_event, foreign_key: { to_table: :events }
      t.datetime :created_at, null: false

      t.index :action
      t.index :code
      t.index :created_at
    end

    # ADR-0001 §2: history is append-only, whoever the caller.
    reversible do |direction|
      direction.up do
        execute <<~SQL
          CREATE TRIGGER events_refuse_update BEFORE UPDATE ON events
          BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
        SQL
        execute <<~SQL
          CREATE TRIGGER events_refuse_delete BEFORE DELETE ON events
          BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
        SQL
      end

      direction.down do
        execute "DROP TRIGGER IF EXISTS events_refuse_update"
        execute "DROP TRIGGER IF EXISTS events_refuse_delete"
      end
    end
  end
end
