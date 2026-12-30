require "test_helper"
require Rails.root.join("db/migrate/20261230045500_remove_retry_of_from_doors_attempts")

# The column a retry had (P6-10b), out on files of their own: SQLite builds the table again for it, with an export and an older attempt
# pointing at its rows, and no run of his may be lost by that.
class Doors::Attempt::RetryOfMigrationTest < ActiveSupport::TestCase
  RAN = { "door" => "docs", "kind" => "drive_doc", "payload_digest" => "abc", "presence" => "owner", "status" => "falhou", "message" => "não respondeu\u2028ç", "created_at" => "2026-12-20 12:00:00" }.freeze

  setup do
    @folder = Dir.mktmpdir
    file = File.join(@folder, "tentativas.sqlite3")
    Backup::Source.open(ApplicationRecord.connection_db_config.database) { it.execute("VACUUM INTO ?", [ file ]) }
    @database = ActiveRecord::ConnectionAdapters::SQLite3Adapter.new(adapter: "sqlite3", database: file)
  end

  teardown do
    @database.disconnect!
    FileUtils.remove_entry(@folder)
  end

  test "goes back and comes again with every attempt, what points at each, the keys and the indexes" do
    made = shape
    migrate :down
    assert_equal [ [ [ "retry_of_id" ], true ] ], shape[:indexes] - made[:indexes]
    assert_equal [ %w[ retry_of_id doors_attempts ] ], shape[:keys] - made[:keys]

    first = insert("doors_attempts", RAN.merge("harness_id" => harness))
    again = insert("doors_attempts", RAN.merge("harness_id" => harness, "status" => "ok", "retry_of_id" => first))
    export = insert("exports", "code" => "EXP-9999", "kind" => "goal", "formats" => "[]", "destinations" => "[]", "payload_digest" => "abc", "status" => "publicado",
      "attempt_id" => again, "created_at" => "2026-12-20 12:00:00", "updated_at" => "2026-12-20 12:00:00")
    before = attempts

    migrate :up
    assert_equal made, shape
    assert_equal before.map { it.except("retry_of_id") }, attempts
    assert_equal again, @database.select_value("SELECT attempt_id FROM exports WHERE id = #{export}")
    assert_empty @database.select_rows("PRAGMA foreign_key_check")
    assert_raises(ActiveRecord::InvalidForeignKey) { @database.execute("DELETE FROM doors_attempts WHERE id = #{again}") }
  end

  private
    def harness = @database.select_value("SELECT MIN(id) FROM harnesses")

    def insert(table, row)
      @database.execute("INSERT INTO #{table} (#{row.keys.join(", ")}) VALUES (#{row.values.map { @database.quote(it) }.join(", ")})")
      @database.select_value("SELECT last_insert_rowid()")
    end

    # In a transaction, as `db:migrate` runs it.
    def migrate(direction)
      @database.transaction { ActiveRecord::Migration.suppress_messages { RemoveRetryOfFromDoorsAttempts.new.exec_migration(@database, direction) } }
    end

    def attempts = @database.select_all("SELECT * FROM doors_attempts ORDER BY id").to_a

    def shape
      { columns: @database.columns(:doors_attempts).map { [ it.name, it.sql_type, it.null, it.default ] }.sort_by(&:first),
        indexes: @database.indexes(:doors_attempts).map { [ it.columns, it.unique ] }.sort_by(&:to_s),
        counted: @database.select_value("SELECT sql FROM sqlite_schema WHERE name = 'doors_attempts'").include?("AUTOINCREMENT"),
        keys: @database.foreign_keys(:doors_attempts).map { [ it.column, it.to_table ] }.sort }
    end
end
