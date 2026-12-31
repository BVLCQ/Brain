# What someone typed, as Brain 2's search read it (search.py, index.py): folded like a name (no accents, lowercase),
# one term per word, words of one letter or with no letter or digit (`--`, `**`) dropped, and any accepted form of a
# code (`A-0146`, `task-146`) read as its current one, the form the index holds. Every term must match; when that finds
# nothing, any one term does, and the results are marked partial.
#
#   query = Search::Query.new("forno lenha")
#   query.records   # => [ #<Task code: "TASK-0901">, … ], best first; each answers hit.score
#   query.partial?  # => false
class Search::Query
  LIMIT = 20

  attr_reader :terms, :limit

  def initialize(text, limit: LIMIT)
    @terms = Folding.fold(text.to_s.scrub.tr("\0", " ")).split.filter_map { term_for(it) }
    @limit = limit
  end

  def records
    load_records
    @records
  end

  def partial?
    load_records
    @partial
  end

  # Why nothing found may be a fault of Brain's and not "não consta", in words; nil when it is not (issue #112). Asked only
  # of an empty answer, so a search that finds something pays nothing for it. The words send him to Saúde, which then looks
  # again: its last report may be from before.
  def doubt
    return if terms.empty? || records.any?

    doubted.tap { Rails.cache.delete(Health::Report::CACHE_KEY) if it }
  end

  # Whether it could not look at all: nothing found then says nothing.
  def failed?
    load_records
    @failed
  end

  private
    def doubted
      if failed?
        I18n.t("search.doubts.failed")
      elsif (count = Search::Standing.new.out).positive?
        I18n.t("search.doubts.out", count:)
      end
    rescue ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true)
      I18n.t("search.doubts.unknown")
    end

    def term_for(word)
      Codes.parse(word) || (word if word.length > 1 && word.match?(/[[:alnum:]]/))
    end

    def load_records
      return if defined?(@records)

      @records, @partial, @failed = [], false, false

      if terms.any? && limit.positive?
        @records = matching(terms, limit).to_a

        if @records.empty? && terms.many?
          @records = any_term_records
          @partial = @records.any?
        end
      end
    rescue ActiveSearch::AdapterError, ActiveRecord::StatementInvalid => error
      Rails.error.report(error, handled: true)
      @records, @partial, @failed = [], false, true
    end

    # Brain 2 searched again term by term, three times the limit each; a record found by several terms is kept once.
    def any_term_records
      terms.flat_map { matching([ it ], limit * 3).to_a }.sort_by { it.hit.score }.uniq.first(limit)
    end

    def matching(terms, limit)
      Search.index.search(terms.join(" ")).native { weighted(it) }.limit(limit).results
    end

    # FTS5 takes the ranking function for one query as a constraint on its rank column. Its rank is negative, the best
    # match lowest.
    def weighted(relation)
      relation.where("#{relation.table_name}_fts.rank MATCH ?", Search::RANKING)
    end
end
