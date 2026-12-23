# The triggers on the Core's tables: what this version's schema says (`known`, from db/schema.rb) and what a database has (`of`),
# each by its name. An extension's, on tables of its own, are in neither.
module Backup::Restore::Rules
  # An `execute` of the schema's file (config/initializers/schema_triggers.rb writes one for each trigger).
  STATEMENT = /^\s*execute <<~'SQL'[^\n]*\n(.*?)^\s*SQL$/m
  TRIGGER = /\A\s*CREATE TRIGGER (\S+)/
  # Rails' own two, which the schema's file does not name.
  RAILS = %w[ schema_migrations ar_internal_metadata ].freeze

  class << self
    def known
      schema.scan(STATEMENT).flatten.filter_map { |sql| [ sql[TRIGGER, 1], plain(sql) ] if sql.match?(TRIGGER) }.to_h
    end

    def of(database)
      Backup::Source.open(database) { it.execute("SELECT name, tbl_name, sql FROM sqlite_schema WHERE type = 'trigger'") }
        .select { |_, table, _| cores?(table) }.to_h { |name, _, sql| [ name, plain(sql) ] }
    end

    private
      # SQLite keeps the table's name as whoever wrote the trigger spelled it, in any case. The shadow tables of a search index
      # have its name before theirs.
      def cores?(table)
        table = table.downcase
        table.in?(tables) || virtual.any? { table.start_with?("#{it}_") }
      end

      def tables = RAILS + virtual + schema.scan(/^\s*create_table "([^"]+)"/).flatten + schema.scan(/^\s*CREATE VIEW (\S+)/).flatten
      def virtual = schema.scan(/^\s*create_virtual_table "([^"]+)"/).flatten
      def schema = Rails.root.join("db/schema.rb").read
      def plain(sql) = sql.to_s.squish.delete_suffix(";")
  end
end
