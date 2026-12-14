# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_14_202323) do
  create_table "events", force: :cascade do |t|
    t.string "action", null: false
    t.string "eventable_type"
    t.integer "eventable_id"
    t.string "code"
    t.string "actor_kind", null: false
    t.string "actor_name"
    t.string "presence", null: false
    t.string "prov"
    t.string "source"
    t.text "quote"
    t.date "occurred_on", null: false
    t.json "particulars", default: {}, null: false
    t.integer "undoes_event_id"
    t.datetime "created_at", null: false
    t.index ["action"], name: "index_events_on_action"
    t.index ["code"], name: "index_events_on_code"
    t.index ["created_at"], name: "index_events_on_created_at"
    t.index ["eventable_type", "eventable_id"], name: "index_events_on_eventable"
    t.index ["undoes_event_id"], name: "index_events_on_undoes_event_id"
  end

  create_table "id_sequences", force: :cascade do |t|
    t.string "prefix", null: false
    t.integer "last_number", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["prefix"], name: "index_id_sequences_on_prefix", unique: true
  end

  add_foreign_key "events", "events", column: "undoes_event_id"

  # Triggers defined in this database (SQLite only).
  execute <<~'SQL' # events_refuse_delete
    CREATE TRIGGER events_refuse_delete BEFORE DELETE ON events
    BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
  SQL
  execute <<~'SQL' # events_refuse_update
    CREATE TRIGGER events_refuse_update BEFORE UPDATE ON events
    BEGIN SELECT RAISE(ABORT, 'events are immutable'); END
  SQL
end
