# db/schema.rb keeps Brain 2's index views (P4-04a), so every database built from it, the test databases included,
# answers Brain 2's SQL. Rails' schema.rb has no word for a view: each is dumped as an `execute`, as SchemaTriggers
# dumps the triggers.
module SchemaViews
  # Rails tags the queries it runs with `/*application='Brain'*/` in development, and SQLite stores a view's
  # statement as executed — tags and all, wherever they sit in it, one more with every schema load or re-creation.
  # Dumping the stored SQL verbatim grew db/schema.rb's view blocks a line per view per migration, so the dump
  # strips the tags and stays byte-identical across migrations.
  QUERY_TAG = %r{\s*/\*application=.*?\*/}m

  def self.strip_query_tag(sql)
    sql.gsub(QUERY_TAG, "").strip
  end

  private
    def virtual_tables(stream)
      super
      views(stream)
    end

    def views(stream)
      if (views = @connection.select_rows(<<~SQL, "SCHEMA")).any?
        SELECT name, sql FROM sqlite_master WHERE type = 'view' ORDER BY name
      SQL
        stream.puts
        stream.puts "  # Brain 2's index views (P4-04a), defined in their migration."
        views.each do |name, sql|
          stream.puts "  execute <<~'SQL' # #{name}"
          SchemaViews.strip_query_tag(sql).each_line { |line| stream.puts "    #{line.rstrip}" }
          stream.puts "  SQL"
        end
      end
    end
end

ActiveSupport.on_load(:active_record_sqlite3adapter) do
  ActiveRecord::ConnectionAdapters::SQLite3::SchemaDumper.prepend SchemaViews
end
