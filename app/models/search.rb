# Full-text search over every searchable record (spec/02 §5), on the FTS5 index of config/search.rb. Brain 2's ranking
# (index.py): bm25 with the title weighed three times, every term required, then any term, marked partial.
module Search
  # The bm25 weights of the index's text fields, in their order: code, title, content.
  RANKING = "bm25(1.0, 3.0, 1.0)"

  def self.table_name_prefix
    "search_"
  end

  def self.index
    ActiveSearch.index(:searchable)
  end
end
