# What a copy carries besides the database, in plain JSON a person or another program can read without Brain (ADR-0001 item
# 5, C-01, J-04): the history, one event a line, and the setup. Both are read from the copy's own database, so they are its
# same moment.
module Backup::Export
  # The rows that are the owner's setup (B-12). No secret is among them: a credential is named, never carried, so he knows
  # which keys to paste again.
  SETTINGS = %w[ profiles areas shifts preferences door_settings extensions sources repositories memory_setups ].freeze

  # What a reader that splits lines the Unicode way takes for the end of one (U+0085, U+2028, U+2029).
  SEPARATORS = /[\u0085\u2028\u2029]/

  extend self

  def events(database, target)
    write(target) do |file|
      each_row(database, "events") { file.puts(json(it)) }
    end
  end

  def settings(database, target)
    tables = SETTINGS & tables_of(database)
    bag = tables.index_with { |table| [].tap { |rows| each_row(database, table) { rows << it } } }
    keys = Backup::Source.open(database) { |copy| copy.execute("SELECT key FROM credentials ORDER BY key").flatten }

    write(target) { it.puts(json(bag.merge("credentials" => keys))) }
  end

  # How many rows each table of a database holds, SQLite's own and the search's virtual ones aside.
  def rows(database)
    tables = tables_of(database)
    Backup::Source.open(database) { |copy| tables.index_with { copy.get_first_value(%(SELECT COUNT(*) FROM "#{it.gsub('"', '""')}")) } }
  end

  private
    def tables_of(database)
      Backup::Source.open(database) do |copy|
        copy.execute("SELECT name FROM sqlite_schema WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND sql NOT LIKE 'CREATE VIRTUAL%' ORDER BY name").flatten
      end
    end

    # Each row as a hash, a JSON column as what it holds.
    def each_row(database, table)
      Backup::Source.open(database) do |copy|
        nested = copy.table_info(table).select { it["type"].to_s.casecmp?("json") }.map { it["name"] }
        copy.prepare("SELECT * FROM #{table} ORDER BY id") do |statement|
          statement.execute.each_hash do |row|
            nested.each { |column| row[column] = JSON.parse(row[column]) if row[column] }
            yield row
          end
        end
      end
    end

    def json(value)
      JSON.generate(value).gsub(SEPARATORS) { format("\\u%04x", it.ord) }
    end

    def write(target, &)
      File.open(target, File::WRONLY | File::CREAT | File::EXCL, 0o600, encoding: "UTF-8", &)
    end
end
