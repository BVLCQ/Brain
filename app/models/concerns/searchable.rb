# A record the search finds (spec/02 §5). It answers `search_document`, its text; the index is given `search_entry`: the same,
# with what no index takes put out of it, a NUL or bytes that are no text. The record keeps them.
module Searchable
  extend ActiveSupport::Concern

  included do
    has_search index: :searchable, async: false, serializer: :search_entry

    # The association whose people's names its text takes too, a line each. When one of them changes, Search::NamesJob writes
    # the text again, and Search::Standing counts it until then.
    class_attribute :search_names_from, instance_accessor: false
    # The associations its text reads, for whoever makes the text of many (Search::Standing).
    class_attribute :search_reads, instance_accessor: false, default: []
  end

  class_methods do
    def naming(people)
      where(id: joins(search_names_from).where(people: { id: people }).select(:id))
    end
  end

  def search_entry
    search_document.transform_values { it&.to_s&.scrub(" ")&.tr("\0", " ") }
  end
end
