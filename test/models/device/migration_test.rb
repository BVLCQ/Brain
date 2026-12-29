require "test_helper"
require Rails.root.join("db/migrate/20261229154200_create_devices")

# The column `events` gets (P8-13), on files of their own: history is the one table that can neither lose a row nor its triggers
# (ADR-0001). A file starts as db/schema.rb makes it, which is what a new install has; one that went back and came again is what
# an install that was here before has.
class Device::MigrationTest < ActiveSupport::TestCase
  SAID = { "action" => "forno_aceso", "actor_kind" => "system", "presence" => "system", "occurred_on" => "2026-12-29", "created_at" => "2026-12-29 12:00:00", "particulars" => %({"a":"\u2028ç"}) }.freeze

  setup do
    @folder = Dir.mktmpdir
    file = File.join(@folder, "historia.sqlite3")
    Backup::Source.open(ApplicationRecord.connection_db_config.database) { it.execute("VACUUM INTO ?", [ file ]) }
    @database = ActiveRecord::ConnectionAdapters::SQLite3Adapter.new(adapter: "sqlite3", database: file)
    3.times { say }
    @database.execute("INSERT INTO events (#{SAID.keys.join(", ")}, undoes_event_id) VALUES (#{SAID.values.map { @database.quote(it) }.join(", ")}, (SELECT MAX(id) FROM events))")
  end

  teardown do
    @database.disconnect!
    FileUtils.remove_entry(@folder)
  end

  test "goes back and comes again, twice, with the same tables, triggers, indexes, keys and events" do
    made, history = shape, events
    before = nil

    2.times do
      migrate :down
      assert_not @database.table_exists?(:devices)
      assert_not_includes @database.columns(:events).map(&:name), "device_id"
      assert_equal made[:triggers], shape[:triggers]
      before ? assert_equal(before, shape) : before = shape
      assert_kept history

      migrate :up
      assert_equal made, shape
      assert_kept history
    end
  end

  test "adds the column without writing the events again, however many there are" do
    migrate :down
    200.times { say }
    before = rows_written
    migrate :up
    assert_operator rows_written - before, :<, 20

    before = rows_written
    migrate :down
    assert_operator rows_written - before, :>, 200, "the way back does build the table again, and is seen to"
  end

  private
    def say = @database.execute("INSERT INTO events (#{SAID.keys.join(", ")}) VALUES (#{SAID.values.map { @database.quote(it) }.join(", ")})")

    # In a transaction, as `db:migrate` runs it.
    def migrate(direction) = @database.transaction { ActiveRecord::Migration.suppress_messages { CreateDevices.new.exec_migration(@database, direction) } }

    def rows_written = @database.select_value("SELECT total_changes()")

    # Each by its name: where a column or a key stands says nothing.
    def shape
      { tables: @database.tables.sort, triggers: @database.select_rows("SELECT name, tbl_name, sql FROM sqlite_schema WHERE type = 'trigger' ORDER BY name"),
        views: @database.views.sort, columns: @database.columns(:events).map { [ it.name, it.sql_type, it.null, it.default ] }.sort_by(&:first),
        indexes: %i[ events devices ].select { @database.table_exists?(it) }.flat_map { |table| @database.indexes(table).map { [ it.name, it.columns, it.unique, it.where ] } }.sort_by(&:first),
        keys: @database.foreign_keys(:events).map { [ it.column, it.to_table, it.primary_key, it.on_delete ] }.sort }
    end

    def events = @database.select_all("SELECT * FROM events ORDER BY id").to_a.map { it.except("device_id") }

    def assert_kept(history)
      assert_equal history, events
      assert_operator history.size, :>=, 4
      assert_empty @database.select_rows("PRAGMA foreign_key_check")
      [ "UPDATE events SET action = 'x'", "DELETE FROM events" ].each do |write|
        assert_match(/events are immutable/, assert_raises(ActiveRecord::StatementInvalid, write) { @database.execute(write) }.message)
      end
      say.then { history.replace(events) }
    end
end
