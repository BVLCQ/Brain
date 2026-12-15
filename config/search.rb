# One FTS5 index for every searchable record, as Fizzy keeps one (spec/02 §5). Models join it with `has_search`, and
# every read and write goes through ActiveSearch.index(:searchable), never straight to search_records.
#
# The text fields are the FTS5 columns, in this order, which Search::RANKING weighs: the code (any accepted form of a
# code is searched as its current one), the title or name, and the rest of the record's text.
ActiveSearch.define_index(:searchable, polymorphic: true, document_class: "Search::Record") do
  text :code
  text :title
  text :content
end
