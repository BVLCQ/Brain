# db/schema.rb keeps SQLite's triggers (the events immutability of ADR-0001), so every database built from it, the
# test databases included, has them. Rails' schema.rb has no word for a trigger: each is dumped as an `execute`.
module SchemaTriggers
  private
    def virtual_tables(stream)
      super
      triggers(stream)
    end

    def triggers(stream)
      if (triggers = @connection.select_rows(<<~SQL, "SCHEMA")).any?
        SELECT name, sql FROM sqlite_master WHERE type = 'trigger' ORDER BY tbl_name, name
      SQL
        stream.puts
        stream.puts "  # Triggers defined in this database (SQLite only)."
        triggers.each do |name, sql|
          stream.puts "  execute <<~'SQL' # #{name}"
          sql.each_line { |line| stream.puts "    #{line.rstrip}" }
          stream.puts "  SQL"
        end
      end
    end
end

ActiveSupport.on_load(:active_record_sqlite3adapter) do
  ActiveRecord::ConnectionAdapters::SQLite3::SchemaDumper.prepend SchemaTriggers
end
