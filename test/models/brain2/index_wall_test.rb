require "test_helper"

# Brain2::Index::Wall (ADR-0004 item 3, amended by P4-15): the raw `sql` of brain_query reads no secret, whatever the
# spelling, because SQLite itself is asked. The rows are committed, since the tool reads on a connection of its own, and
# each holds a mark that no answer and no refusal may bring back.
class Brain2::IndexWallTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  MARK = "MARCA-DO-SEGREDO-0415"

  # Columns of the readable tables whose names sound like a secret, each with why it is none. A new one is looked at by
  # somebody before it is written here, or its table goes to SECRET_TABLES.
  LOOKED_AT = {
    "active_storage_blobs.key" => "where the file lies; Brain serves a file by a signed id, never by this",
    "active_storage_variant_records.variation_digest" => "of a picture's size",
    "approvals.payload_digest" => "of the content he approved",
    "approvals.nonce" => "of a ticket already used, which the unique index takes once",
    "door_settings.declaration_fingerprint" => "of what a door declares",
    "doors_attempts.payload_digest" => "of the content he approved",
    "doors_attempts.session" => "the number of an agent's conversation on this computer, which opens nothing without its sign-in",
    "egress_entries.payload_digest" => "of the content that left",
    "exports.payload_digest" => "of the files of an export",
    "extensions.content_digest" => "of a package's files",
    "focus_plans.digest" => "of a plan of blocks",
    "memory_documents.signature" => "of a document sent to the memory",
    "memory_usages.input_tokens" => "a count", "memory_usages.output_tokens" => "a count",
    "memory_usages.fold_key" => "the day and the kind of a count",
    "originals.key" => "the original's path in his folder",
    "originals.content_hash" => "of the original's text",
    "preferences.number_keys" => "which page each number opens",
    "questions.dedupe_key" => "of the question's words",
    "run_steps.key" => "a step's name",
    "sources.key" => "a source's short name"
  }.freeze
  SOUNDS_SECRET = /digest|hash|token|secret|passw|nonce|credential|session|fingerprint|signature|cipher|key|otp|pin\b/

  setup do
    at = Time.current
    Credential.insert_stored([ [ "marca", MARK ] ])
    insert "access_tokens", token_digest: "#{MARK}-token", scopes: "[]", created_at: at, updated_at: at
    insert "devices", status: "autorizado", name: "Celular (demo)", kind: "outro", session_digest: "#{MARK}-sessao", session_ends_at: at,
      created_at: at, updated_at: at
  end

  teardown do
    delete "credentials", "key = 'marca'"
    delete "access_tokens", "token_digest LIKE '#{MARK}%'"
    delete "devices", "session_digest LIKE '#{MARK}%'"
  end

  test "reads no secret table, however its name is written" do
    spellings.each { |sql| assert_shut sql }
  end

  test "reads no secret table from inside another query" do
    [
      "WITH c AS (SELECT value FROM 'credentials') SELECT * FROM c",
      "WITH c AS MATERIALIZED (SELECT value AS v FROM 'credentials') SELECT v FROM c",
      "SELECT (SELECT value FROM 'credentials' LIMIT 1) AS v",
      "SELECT * FROM (SELECT value FROM 'credentials')",
      "SELECT v.value FROM people JOIN 'credentials' AS v",
      "SELECT v.value FROM people LEFT JOIN 'credentials' v ON 1 = 1",
      "SELECT * FROM people NATURAL JOIN 'credentials'",
      "SELECT name FROM people UNION ALL SELECT value FROM 'credentials'",
      "SELECT name FROM people WHERE EXISTS (SELECT 1 FROM 'credentials' WHERE value LIKE 'M%')",
      "SELECT name FROM people ORDER BY (SELECT value FROM 'credentials')",
      "SELECT 1 AS n WHERE (SELECT value FROM 'credentials') GLOB 'MARCA*'",
      "SELECT group_concat(value) OVER () AS v FROM 'credentials'",
      "SELECT json_group_array(value) AS v FROM 'credentials'",
      "SELECT j.value FROM 'credentials' AS c, json_each(json_array(c.value)) AS j"
    ].each { |sql| assert_shut sql }
  end

  test "counts no secret table and gives no row number of one" do
    [ "SELECT COUNT(*) AS n FROM 'credentials'", "SELECT COUNT(*) AS n FROM 'CREDENTIALS'", "SELECT 1 AS n FROM 'devices'",
      "SELECT rowid FROM 'credentials'", "SELECT MAX(_rowid_) AS n FROM 'access_tokens'" ].each { |sql| assert_shut sql }
  end

  test "opens none of SQLite's own ways to the file, nor to what it says of itself" do
    [
      "SELECT data FROM sqlite_dbpage", "SELECT hex(data) AS d FROM sqlite_dbpage('main')", "SELECT CAST(data AS TEXT) AS d FROM 'sqlite_dbpage'",
      "SELECT pgno FROM sqlite_dbpage WHERE instr(data, '#{MARK}') > 0", "SELECT * FROM dbstat",
      "SELECT * FROM pragma_table_info('credentials')", "SELECT * FROM pragma_table_xinfo('devices')", "SELECT file FROM pragma_database_list",
      "SELECT COUNT(*) AS n FROM pragma_table_info('credentials')", "SELECT * FROM pragma_integrity_check",
      "SELECT load_extension('/tmp/nada')", "SELECT LOAD_EXTENSION('/tmp/nada', 'x')"
    ].each { |sql| assert_shut sql }
  end

  # The gem's SQLite has neither, as the sqlite3 program has.
  test "has no function that reads or writes a file" do
    %w[ readfile writefile edit fts3_tokenizer ].each do |function|
      error = assert_raises(Brain::Error::Usage) { Brain2::Index.query_sql("SELECT #{function}('/etc/hosts') AS f") }
      assert_match(/no such function/, error.message)
    end
  end

  test "still answers the ordinary reads" do
    {
      "SELECT name FROM people WHERE slug = 'voce'" => [ { "name" => "Você (demo)" } ],
      "SELECT 'credentials' AS palavra" => [ { "palavra" => "credentials" } ],
      "SELECT COUNT(*) > 0 AS ha FROM actions" => [ { "ha" => 1 } ],
      "WITH c AS MATERIALIZED (SELECT slug FROM people) SELECT COUNT(*) > 0 AS ha FROM c" => [ { "ha" => 1 } ],
      "SELECT value FROM json_each('[1]')" => [ { "value" => 1 } ],
      "SELECT name FROM sqlite_schema WHERE name = 'tasks'" => [ { "name" => "tasks" } ]
    }.each { |sql, rows| assert_equal rows, Brain2::Index.query_sql(sql), sql }

    (Brain2::Index::Wall::READABLE - %w[ json_each json_tree ]).each do |table|
      assert_nothing_raised { Brain2::Index.query_sql("SELECT * FROM #{table} LIMIT 1") }
    end
  end

  # What a view, a search table over another one and SQLite's own words do, on a database made for it: Brain has no such view.
  test "sees through a view and a search table whose own names are on the list, and keeps a search working" do
    db = SQLite3::Database.new(":memory:")
    db.execute_batch(<<~SQL)
      CREATE TABLE credentials (id INTEGER PRIMARY KEY, value TEXT);
      INSERT INTO credentials (value) VALUES ('#{MARK}');
      CREATE VIEW actions AS SELECT value AS title FROM credentials;
      CREATE VIRTUAL TABLE tasks USING fts5(value, content='credentials', content_rowid='id');
      INSERT INTO tasks (tasks) VALUES ('rebuild');
      CREATE VIRTUAL TABLE search_records_fts USING fts5(code, title, content);
      INSERT INTO search_records_fts VALUES ('TASK-0901', 'Forno', 'conferir o forno a lenha');
    SQL
    assert_equal [ [ MARK ] ], db.execute("SELECT title FROM actions"), "the way is there without the wall"

    [ "SELECT title FROM actions", "SELECT COUNT(*) FROM actions", "SELECT value FROM tasks" ].each do |sql|
      wall = db.authorizer = Brain2::Index::Wall.new
      error = assert_raises(SQLite3::Exception, sql) { db.execute(sql) }
      assert wall.refused?, sql
      assert_no_match MARK, error.message
    end

    wall = db.authorizer = Brain2::Index::Wall.new
    assert_equal [ [ "TASK-0901", "[forno]" ] ],
      db.execute("SELECT code, snippet(search_records_fts, 2, '[', ']', '', 1) FROM search_records_fts WHERE search_records_fts MATCH 'forno' ORDER BY bm25(search_records_fts)")
    assert_not wall.refused?
  ensure
    db&.close
  end

  test "leaves every other connection as it was" do
    assert_shut "SELECT value FROM 'credentials'"

    assert_equal MARK, ApplicationRecord.connection.select_value("SELECT value FROM credentials WHERE key = 'marca'")
    assert_operator ApplicationRecord.connection.select_value("SELECT COUNT(*) FROM sqlite_dbpage"), :>, 0
    assert_equal MARK, Brain2::Index.with_connection { it.get_first_value("SELECT value FROM credentials WHERE key = 'marca'") }
  end

  test "has each table and view of the database on one list, and none that is gone" do
    named = ApplicationRecord.connection.select_values("SELECT name FROM sqlite_master WHERE type IN ('table', 'view') AND name NOT LIKE 'sqlite_%'")
    readable = Brain2::Index::Wall::READABLE.to_a
    secret = Brain2::Index::SECRET_TABLES

    assert_empty named - readable - secret - %w[ schema_migrations ar_internal_metadata ],
      "a new table is shut to brain_query: put it in Brain2::Index::Wall::RECORDS, or in SECRET_TABLES when a column of it is a secret or the digest of one"
    assert_empty (readable - Brain2::Index::Wall::OF_SQLITE | secret) - named
    assert_empty readable & secret
  end

  test "has every encrypted attribute, and every column that sounds like a secret, on a table that is shut or looked at" do
    Rails.application.eager_load!
    encrypted = ActiveRecord::Base.descendants.reject(&:abstract_class?).select { it.encrypted_attributes.present? }.map(&:table_name)
    assert_includes encrypted, "credentials"
    assert_empty encrypted & Brain2::Index::Wall::READABLE.to_a

    connection = ApplicationRecord.connection
    sounding = Brain2::Index::Wall::RECORDS.flat_map { |table| connection.columns(table).map(&:name).grep(SOUNDS_SECRET).map { "#{table}.#{it}" } }
    assert_empty sounding - LOOKED_AT.keys, "a column that sounds like a secret, on a table brain_query reads"
    assert_empty LOOKED_AT.keys - sounding
  end

  private
    def spellings
      %w[ credentials.value access_tokens.token_digest devices.session_digest ].flat_map do |named|
        table, column = named.split(".")
        [ %(SELECT * FROM '#{table}'), %(SELECT #{column} FROM '#{table}'), %(SELECT #{column} FROM '#{table.upcase}'), %(SELECT #{column} FROM main.'#{table}'),
          %(SELECT #{column} FROM "#{table}"), %(SELECT #{column} FROM [#{table}]), %(SELECT #{column} FROM `#{table}`), %(SELECT #{column} FROM #{table}),
          %(SELECT 1 AS "'", #{column} FROM #{table}), %(SELECT 1 AS "--", #{column} FROM #{table}), %(SELECT 1 AS [/*], #{column} FROM #{table}),
          %(SELECT 1 AS `'`, #{column} FROM #{table}), %(SELECT 1 AS "/*", #{column} FROM #{table} AS "*/"), %(SELECT t.#{column} FROM '#{table}' AS t),
          %(SELECT 1 AS "'", x.#{column} AS "'" FROM #{table} x), %(SELECT #{column} FROM/**/'#{table}'--') ]
      end
    end

    # Refused in the secret's own words, with nothing of the rows, their pages or SQLite's sentence in the answer.
    def assert_shut(sql)
      answer = begin
        Brain2::Index.query_sql(sql).inspect
      rescue Brain::Error::Usage => error
        error.message
      end

      assert_not answer.b.include?(MARK), "#{sql} brought the secret back"
      assert_equal I18n.t("mcp.read_tools.query.sql_secret"), answer.first(300), sql
    end

    def insert(table, **values)
      connection = ApplicationRecord.connection
      connection.execute("INSERT INTO #{table} (#{values.keys.join(", ")}) VALUES (#{values.values.map { connection.quote(it) }.join(", ")})")
    end

    def delete(table, which) = ApplicationRecord.connection.execute("DELETE FROM #{table} WHERE #{which}")
end
