# This database with nothing of anybody's in it, as a clean install's: every record goes but the events, which are never deleted,
# and the Core's own settings. The test's transaction puts it all back.
module EmptyBrain
  KEPT = %w[ schema_migrations ar_internal_metadata events preferences access_tokens ].freeze

  def empty_the_brain
    connection = ActiveRecord::Base.connection
    connection.execute("PRAGMA defer_foreign_keys = ON")
    (connection.tables.grep_v(/\Asearch_records/) - KEPT).each { connection.execute("DELETE FROM #{connection.quote_table_name(it)}") }
    ActiveRecord::Base.connection.clear_query_cache
  end
end
