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
    # Whether the search's tables do not hold together, or a real search, by the code of its newest entry, does not find it.
    def damaged?(machine)
      machine.search_damaged? || !answers?
    end

    # The ids, of these, whose entry is missing or is not what the record says now.
    def wrong(model, ids)
      written = texts(model, ids)
      model.where(id: ids).includes(model.search_reads).reject { written[it.id.to_s] == text_of(it) }.map(&:id)
    end

    def texts(model, ids)
      Search::Record.where(searchable_type: model.name, searchable_id: ids.map(&:to_s))
        .joins("JOIN search_records_fts ON search_records_fts.rowid = search_records.id")
        .pluck(:searchable_id, Arel.sql("search_records_fts.code"), Arel.sql("search_records_fts.title"), Arel.sql("search_records_fts.content"))
        .to_h { |id, *text| [ id, text ] }
    end

    # The ids that have an entry. One with no text is none.
    def entered(model)
      Search::Record.where(searchable_type: model.name)
        .joins("JOIN search_records_fts_docsize ON search_records_fts_docsize.id = search_records.id").select("CAST(searchable_id AS INTEGER)")
    end

    def without_entry(model)
      model.where.not(id: entered(model))
    end

    # The ids whose entry lacks the name of somebody it takes it from now: renamed or merged since. In SQL, whoever's and
    # however many they are.
    def with_old_names(model)
      return [] unless model.search_names_from

      named = model.joins(model.search_names_from).select(model.arel_table[:id].as("record_id"), Person.arel_table[:name].as("name"))
      Search::Record.with(named:).where(searchable_type: model.name)
        .joins("JOIN named ON search_records.searchable_id = CAST(named.record_id AS TEXT)")
        .joins("JOIN search_records_fts ON search_records_fts.rowid = search_records.id")
        .where("instr(char(10) || ifnull(search_records_fts.content, '') || char(10), char(10) || replace(named.name, char(0), ' ') || char(10)) = 0")
        .distinct.pluck("named.record_id")
    end

    # Entries whose record is gone.
    def leftovers(model)
      Search::Record.where(searchable_type: model.name).where.not(searchable_id: model.select("CAST(id AS TEXT)"))
    end

    def code_of(record)
      record.try(:code) || record.try(:slug) || record.try(:original)&.code || "#{record.model_name.human} #{record.id}"
    end

    private
      # A text that cannot be made is never the one the entry has.
      def text_of(record)
        record.search_entry.values_at(:code, :title, :content)
      rescue StandardError => error
        raise if Search.caused_by?(error, Search::OF_THE_FILE)
        :unmade
      end

      # Of the search's own tables alone: a record's that cannot be read is no fault of theirs.
      def answers?
        entries = Search::Record.joins("JOIN search_records_fts ON search_records_fts.rowid = search_records.id")
        code = entries.order(id: :desc).pick(Arel.sql("search_records_fts.code")) or return true
        entries.exists?([ "search_records_fts MATCH ?", %("#{code.delete('"')}") ])
      rescue ActiveRecord::StatementInvalid => error
        raise if Search.caused_by?(error, Search::OF_THE_FILE - Search::DAMAGED)
        false
      end
  end

  # How many records the search does not find, or finds by what they said before.
  def out
    ids_out.sum { |_, ids| ids.size }
  end

  # The codes of the first `limit` of them.
  def codes(limit)
    ids_out.lazy.flat_map { |model, ids| model.where(id: ids.first(limit)).to_a }.first(limit).map { self.class.code_of(it) }
  end

  def leftovers
    @leftovers ||= Search.models.sum { self.class.leftovers(it).count }
  end

  private
    def ids_out
      @ids_out ||= Search.models.to_h { |model| [ model, self.class.without_entry(model).ids | self.class.with_old_names(model) | changed.fetch(model, []) ] }
    end

    # Of the newest records of the last days, those whose entry is not what they say now.
    def changed
      @changed ||= Search.models.select { it.column_names.include?("updated_at") }
        .flat_map { |model| model.where(updated_at: RECENT.ago..).order(updated_at: :desc).limit(RECENT_MAX).pluck(:updated_at, :id).map { [ model, *it ] } }
        .max_by(RECENT_MAX) { |_, at, _| at }.group_by(&:first)
        .to_h { |model, rows| [ model, self.class.wrong(model, rows.map(&:last)) ] }
    end
end
