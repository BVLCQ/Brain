# Full-text search over every searchable record (spec/02 §5), on the FTS5 index of config/search.rb. Brain 2's ranking
# (index.py): bm25 with the title weighed three times, every term required, then any term, marked partial.
module Search
  # The bm25 weights of the index's text fields, in their order: code, title, content.
  RANKING = "bm25(1.0, 3.0, 1.0)"

  # Every model of the Core's with an entry in it.
  MODELS = %w[ Person Task Decision Win Original Artifact ].freeze
  REBUILD_BATCH = 100
  REBUILD_BYTES = 2.megabytes

  # What SQLite says of the file, the disk or a lock, and never of the record it was writing.
  DAMAGED = [ SQLite3::CorruptException, SQLite3::NotADatabaseException ].freeze
  OF_THE_FILE = [ *DAMAGED, SQLite3::FullException, SQLite3::IOException, SQLite3::BusyException, SQLite3::LockedException,
    SQLite3::ReadOnlyException, SQLite3::CantOpenException ].freeze

  # The Core's, and those of the extensions that are on: a record type of the registry that is Searchable.
  def self.models
    types = Brain::Extensions.registry.entries(:record_type).select { Brain::Extensions.on?(it.extension) }
    MODELS.map(&:constantize) + types.map { it.attributes[:model].constantize }.select { it.include?(Searchable) }
  end

  # Writes every entry again and takes out those of records that are gone. An entry is written after its record's commit, so
  # one may be missing or old; a restore is a moment to write them all, as nobody waits for it (Backup::Restore::Outcome).
  def self.rebuild
    rewrite { |_model, ids| ids }
  end

  # The same, only where an entry is missing or is not what its record says (issue #112). Stopped halfway, the next one goes on
  # from what is left. `damaged` is that the search does not hold together (Search::Standing): its tables are made again first.
  def self.repair(damaged: false)
    Search::Table.make_again if damaged
    rewrite { |model, ids| Search::Standing.wrong(model, ids) }
  end

  # The entries that take these people's names, and their own.
  def self.write_names(people)
    [ Person.where(id: people), *models.select(&:search_names_from).map { it.naming(people) } ].each do |records|
      records.ids.each_slice(REBUILD_BATCH) { |ids| write_again(records.klass, Search::Standing.wrong(records.klass, ids), []) }
    end
  end

  # Answers how many it wrote and took out, the codes of the records the index refused, and the kinds whose own table SQLite
  # cannot read: neither stops the rest.
  def self.rewrite
    counts = { written: 0, removed: 0, refused: [], unread: [] }

    models.each do |model|
      model.in_batches(of: REBUILD_BATCH) { |batch| counts[:written] += write_again(model, yield(model, batch.ids), counts[:refused]) }
      counts[:removed] += Search::Standing.leftovers(model).pluck(:searchable_id)
        .each { |id| index.remove_by_id(URI::GID.build(app: GlobalID.app, model_name: model.name, model_id: id).to_s) }.size
    rescue ActiveRecord::StatementInvalid => error
      raise unless caused_by?(error, DAMAGED)
      counts[:unread] << model.name
    end

    counts.reject { |_, count| count == [] }
  end

  # Each record is read in the transaction it is written in, so a save made meanwhile is never undone, and searching goes on. A
  # transaction ends at REBUILD_BYTES of text too: a hundred long documents would keep every save waiting.
  def self.write_again(model, ids, refused)
    left, before = ids.dup, refused.size

    until left.empty?
      ApplicationRecord.transaction do
        bytes = 0
        bytes += write(model.find_by(id: left.shift), refused) while left.any? && bytes < REBUILD_BYTES
      end
    end

    ids.size - (refused.size - before)
  end

  # One the index does not take is left with no entry, so that Standing goes on counting it.
  def self.write(record, refused)
    return 0 unless record

    index.add(record)
    record.search_entry.values.sum { it.to_s.bytesize }
  rescue StandardError => error
    raise if caused_by?(error, OF_THE_FILE)

    Rails.error.report(error, handled: true, context: { search: record.to_gid.to_s })
    refused << Search::Standing.code_of(record)
    index.remove(record)
    0
  end
  private_class_method :rewrite, :write_again, :write

  def self.caused_by?(error, kinds)
    kinds.any? { error.is_a?(it) } || (error.cause.present? && caused_by?(error.cause, kinds))
  end

  def self.table_name_prefix
    "search_"
  end

  def self.index
    ActiveSearch.index(:searchable)
  end
end
