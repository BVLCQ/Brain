# What the owner decided about a linked document, read from the history (his ruling of 2026-12-22, #70; #71). The rule, in
# one sentence: what he last said of a document on a record stands until he says otherwise, and a source he ever put, or
# asked back, on Fontes is his, so nobody else's act changes the one and no link's act takes the other.
#
# It reads his voice and never just the newest event, since an agent's own act on the document says nothing of his. In
# doubt it is his: a document that may be one he took off counts as that one, and what no event explains he made.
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

  # What anyone else's linking goes against, in the words of its refusal, or nil: he took off this document, or one that
  # may be it (`owner_unlinked`), or his link stands (`owner_linked`). A link that stands is its own document: that he took
  # off one that looks like it says nothing of it.
  def against_linking(standing)
    if standing
      if last_word(own) == :unlinked then :owner_unlinked
      elsif against_changing?(standing) then :owner_linked
      end
    elsif taken_off?
      :owner_unlinked
    end
  end

  # Whether anyone else's change to the standing link of this very document does: his last word on it is the link, it
  # watches (his alone to ask), or nothing says who made it.
  def against_changing?(link)
    last_word(own) == :linked || link.watch || own.empty?
  end

  private
    # What the history says of this very document.
    def own
      @own ||= events.select { DocLink::Ref.certainly_same?(ref_of(it), @ref) }
    end

    # Each document is asked about on its own, so his link of one of two that look alike does not hide that he took off
    # the other.
    def taken_off?
      events.select { DocLink::Ref.possibly_same?(ref_of(it), @ref) }
        .group_by { DocLink::Ref.identity(ref_of(it)) }.each_value.any? { last_word(it) == :unlinked }
    end

    # `:linked` or `:unlinked`, the last thing he said in these events; nil when he said nothing.
    def last_word(events)
      SAID[events.reverse_each.find(&:by_owner?)&.action]
    end

    # Everything the history says of documents on this record, whichever row held them, the import's events included.
    def events
      @events ||= Event.where(action: SAID.keys).where("#{TARGET} = ?", @target).order(:id).to_a
    end

    def ref_of(event)
      (event.particulars["after"] || event.particulars["before"] || event.particulars.dig("v2", "data") || {})["ref"]
    end
end
