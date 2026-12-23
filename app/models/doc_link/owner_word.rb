# What the owner decided about a linked document, read from the history (his ruling of 2026-12-22, #70; #71). The rule, in
# one sentence: what he last said of a document on a record stands until he says otherwise, and a source he ever put, or
# asked back, on Fontes is his, so nobody else's act changes the one and no link's act takes the other.
#
# It reads his voice and never just the newest event, since an agent's own act on the document says nothing of his, and it
# compares documents, never spellings (DocLink::Ref). When the history does not say whose a thing is, it is his.
class DocLink::OwnerWord
  SAID = { "doc_linked" => :linked, "doc_unlinked" => :unlinked, "v2_doc_linked" => :linked, "v2_doc_unlinked" => :unlinked }.freeze
  TARGET = "COALESCE(json_extract(particulars, '$.after.target'), json_extract(particulars, '$.before.target'), code, json_extract(particulars, '$.v2.data.target'))"
  SOURCE_MOVES = %w[ source_added source_listed source_removed ].freeze

  # Whether a link alone made this source: every row the document ever had on Fontes came by a link, and nobody (the
  # owner, a door, an import) ever listed it or asked it back otherwise.
  def self.link_made?(source)
    rows = Event.where(action: SOURCE_MOVES)
      .where("json_extract(particulars, '$.source.kind') = ? AND json_extract(particulars, '$.source.key') = ?", source.kind, source.key)
      .order(:id).pluck(:eventable_id, :action, Arel.sql("json_extract(particulars, '$.link')")).group_by(&:first)

    rows.key?(source.id) && rows.each_value.all? do |moves|
      moves.first.second != "source_removed" && moves.all? { |_, action, link| action == "source_removed" || link.present? }
    end
  end

  def initialize(target, ref)
    @target, @ref = target, ref
  end

  # Whether anyone else's linking goes against what he said: he took the document off, or his link stands.
  def against_linking?(standing)
    last == :unlinked || (standing.present? && against_changing?(standing))
  end

  # Whether anyone else's change to the standing link does: his last word is the link, it watches (his alone to ask), or
  # nothing says who made it.
  def against_changing?(link)
    last == :linked || link.watch || events.empty?
  end

  private
    # `:linked` or `:unlinked`, the last thing he said of the document on this record; nil when he said nothing.
    def last
      @last ||= SAID[events.reverse_each.find(&:by_owner?)&.action]
    end

    # Everything the history says of the document on this record, whichever row held it, the import's events included.
    def events
      @events ||= Event.where(action: SAID.keys).where("#{TARGET} = ?", @target).order(:id).select { DocLink::Ref.same?(ref_of(it), @ref) }
    end

    def ref_of(event)
      (event.particulars["after"] || event.particulars["before"] || event.particulars.dig("v2", "data") || {})["ref"]
    end
end
