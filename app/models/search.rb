# Full-text search over every searchable record (spec/02 §5), on the FTS5 index of config/search.rb. Brain 2's ranking
# (index.py): bm25 with the title weighed three times, every term required, then any term, marked partial.
module Search
  # The bm25 weights of the index's text fields, in their order: code, title, content.
  RANKING = "bm25(1.0, 3.0, 1.0)"

  # Every model with an entry in it.
  MODELS = %w[ Person Task Decision Win Original Artifact ].freeze
  REBUILD_BATCH = 100

  # Writes every entry again and takes out those of records that are gone. An entry is written after its record's commit, so
  # one may be missing or old (issue #112); a restore is a moment to put that right, as nobody waits for it (Backup::Restore::
  # Outcome). Each batch reads its records in the transaction it writes them in, so a save made meanwhile is never undone,
  # and searching goes on.
  def self.rebuild
    MODELS.map(&:constantize).each do |model|
      model.in_batches(of: REBUILD_BATCH) { write_again(model, it.ids) }
      Search::Record.where(searchable_type: model.name).where.not(searchable_id: model.select("CAST(id AS TEXT)")).pluck(:searchable_id)
        .each { |id| index.remove_by_id(URI::GID.build(app: GlobalID.app, model_name: model.name, model_id: id).to_s) }
    end
  end

  def self.write_again(model, ids)
    ApplicationRecord.transaction { model.where(id: ids).each { index.add(it) } }
  end
  private_class_method :write_again

  def self.table_name_prefix
    "search_"
  end

  def self.index
    ActiveSearch.index(:searchable)
  end
end
