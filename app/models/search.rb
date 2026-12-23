# Full-text search over every searchable record (spec/02 §5), on the FTS5 index of config/search.rb. Brain 2's ranking
# (index.py): bm25 with the title weighed three times, every term required, then any term, marked partial.
module Search
  # The bm25 weights of the index's text fields, in their order: code, title, content.
  RANKING = "bm25(1.0, 3.0, 1.0)"

  # Every model of the Core's with an entry in it.
  MODELS = %w[ Person Task Decision Win Original Artifact ].freeze
  REBUILD_BATCH = 100

  # The Core's, and those of the extensions that are on: a record type of the registry that declares `has_search`.
  def self.models
    types = Brain::Extensions.registry.entries(:record_type).select { Brain::Extensions.on?(it.extension) }
    MODELS.map(&:constantize) + types.map { it.attributes[:model].constantize }.select { it.try(:_index_reflections)&.key?(:searchable) }
  end

  # Writes every entry again and takes out those of records that are gone. An entry is written after its record's commit, so
  # one may be missing or old; a restore is a moment to write them all, as nobody waits for it (Backup::Restore::Outcome).
  def self.rebuild
    rewrite { |_model, ids| ids }
  end

  # The same, only where an entry is missing or is not what its record says (issue #112). Answers how many it wrote and took
  # out. Stopped halfway, the next one goes on from what is left. `damaged` is SQLite's word that the full-text table does not
  # hold together (Health::Machine): it is first made again from the texts it has.
  def self.repair(damaged: false)
    ApplicationRecord.connection.execute("INSERT INTO search_records_fts(search_records_fts) VALUES('rebuild')") if damaged
    rewrite { |model, ids| Search::Standing.wrong(model, ids) }
  end

  # Each batch reads its records in the transaction it writes them in, so a save made meanwhile is never undone, and searching
  # goes on.
  def self.rewrite
    counts = models.map do |model|
      written = model.in_batches(of: REBUILD_BATCH).sum { |batch| write_again(model, yield(model, batch.ids)) }
      gone = Search::Standing.leftovers(model).pluck(:searchable_id)
        .each { |id| index.remove_by_id(URI::GID.build(app: GlobalID.app, model_name: model.name, model_id: id).to_s) }
      [ written, gone.size ]
    end

    { written: counts.sum(&:first), removed: counts.sum(&:last) }
  end

  def self.write_again(model, ids)
    ApplicationRecord.transaction { model.where(id: ids).each { index.add(it) } } if ids.any?
    ids.size
  end
  private_class_method :rewrite, :write_again

  def self.table_name_prefix
    "search_"
  end

  def self.index
    ActiveSearch.index(:searchable)
  end
end
