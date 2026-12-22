require "stringio"
require "test_helper"

# The views dumper (config/initializers/schema_views.rb) writes each view's stored CREATE VIEW SQL, and SQLite stores
# the statement as executed — with Rails' query tag (`/*application='Brain'*/`) wherever the query that created it
# carried one, and one more with every schema load or re-creation, so a verbatim dump grew a line per view per
# migration. The dumper strips the tags, so db/schema.rb's view blocks stay byte-identical across migrations.
class SchemaViewsTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  test "strips the query tag a stored CREATE VIEW carries at the tail" do
    stored = "CREATE VIEW things AS\nSELECT 1 AS one\n /*application='Brain'*/"

    assert_equal "CREATE VIEW things AS\nSELECT 1 AS one", SchemaViews.strip_query_tag(stored)
  end

  test "strips the query tag a stored CREATE VIEW carries at the head" do
    stored = " /*application='Brain'*/ CREATE VIEW things AS\nSELECT 1 AS one"

    assert_equal "CREATE VIEW things AS\nSELECT 1 AS one", SchemaViews.strip_query_tag(stored)
  end

  test "strips the query tag a stored CREATE VIEW carries in the middle of a line" do
    stored = "CREATE VIEW things AS\nSELECT 1 AS one /*application='Brain'*/ FROM things"

    assert_equal "CREATE VIEW things AS\nSELECT 1 AS one FROM things", SchemaViews.strip_query_tag(stored)
  end

  test "strips the two query tags a re-created view carries, and stripping twice changes nothing" do
    stored = "CREATE VIEW things AS\nSELECT 1 AS one\n /*application='Brain'*/\n /*application='Brain'*/"
    clean = "CREATE VIEW things AS\nSELECT 1 AS one"

    assert_equal clean, SchemaViews.strip_query_tag(stored)
    assert_equal clean, SchemaViews.strip_query_tag(SchemaViews.strip_query_tag(stored)), "stripping twice changes nothing"
  end

  test "leaves a view's stored SQL that carries no query tag alone" do
    stored = "CREATE VIEW things AS\nSELECT 1 AS one /* a plain comment */"

    assert_equal stored, SchemaViews.strip_query_tag(stored)
  end

  test "dumps a view whose stored SQL carries two query tags clean" do
    scratch = Rails.root.join("tmp/schema_views-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3")
    connected = ActiveRecord::Base.connection_db_config
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: scratch.to_s)
    ActiveRecord::Base.connection.execute("CREATE TABLE things (id INTEGER)")
    ActiveRecord::Base.connection.execute(<<~SQL)
      CREATE VIEW things_view AS
      SELECT 1 AS one
       /*application='Brain'*/
       /*application='Brain'*/
    SQL

    dumped = StringIO.new
    ActiveRecord::ConnectionAdapters::SQLite3::SchemaDumper.dump(ActiveRecord::Base.connection_pool, dumped)

    assert_includes dumped.string,
      "  execute <<~'SQL' # things_view\n    CREATE VIEW things_view AS\n    SELECT 1 AS one\n  SQL"
    assert_not_includes dumped.string, "application=", "the dump carries no query tag"
  ensure
    ActiveRecord::Base.establish_connection(connected)
    FileUtils.rm_f(Dir["#{scratch}*"])
  end

  test "keeps the committed db/schema.rb's view blocks free of the query tag" do
    assert_not_includes Rails.root.join("db/schema.rb").read, "/*application=",
      "the dumper strips the query tag, so the committed file carries none"
  end
end
