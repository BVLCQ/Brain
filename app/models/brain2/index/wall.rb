# What the raw `sql` of `brain_query` may touch (ADR-0004 item 3, amended by P4-15). SQLite asks this object about each
# table, function and pragma while it compiles a statement, with the names it resolved itself, so no spelling of a name, no
# alias, view, join or subquery hides one. A reader of the text cannot promise that: SQLite takes 'credentials' for a table
# where one goes, and "'" for a name.
#
# It lets through what is on a list and nothing else. A table that a later migration makes is shut until somebody puts it
# in RECORDS or in SECRET_TABLES (test/models/brain2/index_wall_test.rb asks for it), and so is what SQLite brings by
# itself: `sqlite_dbpage`, which gives the file's raw pages with every table in them, `dbstat`, the statistics' samples and
# the pragmas read as tables.
class Brain2::Index::Wall
  # The action codes of sqlite3_set_authorizer (sqlite3.h), which the gem does not name.
  PRAGMA, READ, SELECT, FUNCTION, RECURSIVE = 19, 20, 21, 31, 33
  ALLOW, DENY = 0, 1

  # Brain's records and what it keeps of its own work; none of their columns holds a secret or the digest of one.
  RECORDS = %w[
    active_storage_attachments active_storage_blobs active_storage_variant_records approvals areas artifact_people artifacts
    closures connections_probes conversation_turns conversations deciders decisions deliverables doc_links door_settings
    doors_attempts duplicate_pairs egress_entries events evidences exports extension_records extensions focus_plans goals
    harnesses id_sequences involvements memory_documents memory_setups memory_usages narratives opportunities_opportunities
    originals people person_aliases plan_changes preferences processes_processes profiles progress_declarations projects
    proposals question_messages questions repositories run_steps runs search_records shifts sources task_blocks task_notes
    tasks wins
  ].freeze
  # Brain 2's names for them (spec/02 §4).
  VIEWS = %w[ actions aliases deliveries edges opportunities planning processes ].freeze
  # A search reads the parts of its table through this same connection.
  SEARCH = %w[ search_records_fts search_records_fts_config search_records_fts_content search_records_fts_data
    search_records_fts_docsize search_records_fts_idx ].freeze
  # The names of the tables and columns, and the two readers of a JSON value.
  OF_SQLITE = %w[ sqlite_master json_each json_tree ].freeze

  READABLE = [ *RECORDS, *VIEWS, *SEARCH, *OF_SQLITE ].to_set.freeze

  # Whether it refused anything of the statement: SQLite's own words for that name the table and the column.
  def refused? = @refused

  def call(action, name, detail, _database, _through)
    return ALLOW if allows?(action, name.to_s.downcase, detail.to_s.downcase)

    @refused = true
    DENY
  end

  private
    def allows?(action, name, detail)
      case action
      when SELECT, RECURSIVE then true
      when READ then READABLE.include?(name) || names_no_table?(name, detail)
      when FUNCTION then detail != "load_extension"
      when PRAGMA then name == "data_version" # a search asks it whether its table changed
      else false
      end
    end

    # A table no column of which is read (`COUNT(*)`) comes with an empty column and the name as it was typed, and so does a
    # query of the statement's own (`WITH c AS (…) SELECT COUNT(*) FROM c`), which is no table and is on no list.
    def names_no_table?(name, column)
      column.empty? && Brain2::Index::SECRET_TABLES.exclude?(name)
    end
end
