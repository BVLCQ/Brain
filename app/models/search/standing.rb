# Whether the search finds what is saved (issue #112). An entry is written after its record's commit, so a full disk, a kill or
# a fault may leave a record with none, or with an old one: the search would then answer "não consta" of something that is
# there. This only reads; Search.repair puts it right, once a day and from Saúde.
#
# A record with no entry is counted exactly, in SQL, whenever it was saved. One whose text changed is told by building its text
# again, half a second for a thousand tasks, so here only the newest are; the daily repair compares them all.
class Search::Standing
  RECENT = 7.days
  RECENT_MAX = 200

  class << self
    # The ids, of these, whose entry is missing or is not what the record says now.
    def wrong(model, ids)
      written = texts(model, ids)
      model.where(id: ids).reject { written[it.id.to_s] == text_of(it) }.map(&:id)
    end

    def texts(model, ids)
      Search::Record.where(searchable_type: model.name, searchable_id: ids.map(&:to_s))
        .joins("JOIN search_records_fts ON search_records_fts.rowid = search_records.id")
        .pluck(:searchable_id, Arel.sql("search_records_fts.code"), Arel.sql("search_records_fts.title"), Arel.sql("search_records_fts.content"))
        .to_h { |id, *text| [ id, text ] }
    end

    # An entry with no text is none.
    def without_entry(model)
      model.where.not(id: Search::Record.where(searchable_type: model.name)
        .joins("JOIN search_records_fts_docsize ON search_records_fts_docsize.id = search_records.id").select("CAST(searchable_id AS INTEGER)"))
    end

    # Entries whose record is gone.
    def leftovers(model)
      Search::Record.where(searchable_type: model.name).where.not(searchable_id: model.select("CAST(id AS TEXT)"))
    end

    private
      def text_of(record)
        record.search_document.values_at(:code, :title, :content).map { it&.to_s }
      end
  end

  # How many records the search does not find, or finds by what they said before.
  def out
    @out ||= Search.models.sum { self.class.without_entry(it).count } + changed
  end

  def leftovers
    @leftovers ||= Search.models.sum { self.class.leftovers(it).count }
  end

  private
    def changed
      newest = Search.models.select { it.column_names.include?("updated_at") }
        .flat_map { |model| model.where(updated_at: RECENT.ago..).order(updated_at: :desc).limit(RECENT_MAX).pluck(:updated_at, :id).map { [ model, *it ] } }
        .max_by(RECENT_MAX) { |_, at, _| at }

      newest.group_by(&:first).sum { |model, rows| (self.class.wrong(model, rows.map(&:last)) - self.class.without_entry(model).ids).size }
    end
end
