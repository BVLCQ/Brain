# The search index's document table (config/search.rb). Its text sits in search_records_fts; only the sqlite adapter of
# rails-active_search writes either, through ActiveSearch.index(:searchable).
class Search::Record < ApplicationRecord
end
