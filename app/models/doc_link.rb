# A document attached to a process or an opportunity (K-02, Brain 2's `doc link` and `doc unlink`): a playbook, a
# one-pager, a spreadsheet… by its ref (a URL, a Drive id or an original's code). The target is held by its code, since
# it belongs to an extension; one only it can see while it is on is accepted.
#
# A watched link (a playbook or a one-pager in Drive) is a `drive-doc` source on Fontes, so it is re-read when the
# document changes (watch.link_playbook). What Brain reads is the owner's, so watching takes his voice (#71), and the
# source a link put on Fontes goes when no link watches it any more; one the owner or a door listed stays
# (Source.watch_document, Source#release).
#
# Linking is a fact, and what the owner linked, or took off, is his word: an agent alone never changes it back, by the
# command, an undo or a redo (his ruling of 2026-12-22, #70). It still changes what it linked itself.
class DocLink < ApplicationRecord
  include Eventable, Refusable

  KINDS = %w[ playbook one-pager planilha artefato apresentacao pasta fontes fonte outro ].freeze
  WATCH_KINDS = %w[ playbook one-pager ].freeze
  # The longest ref a link takes, in bytes (spec/03: every string has a cap): escaped, it is a page's address too.
  REF_MAX = 2_000
  # How much of it a page's line, a dialog's title or a toast shows.
  LABEL_MAX = 200
  # The same in a toast, which covers what he is reading: the line stays under a third of a phone's height.
  TOAST_MAX = 60

  # Linking again over a link puts the one it replaced back; unlinking is undone by linking it again.
  brain2_words({ v2_doc_linked: "DocLink::OwnerWord reads it", v2_doc_unlinked: "DocLink::OwnerWord reads it", v2_doc_suggested: "the agent's own work",
    v2_doc_synced: "the agent's own work", v2_doc_close_approved: "his yes to one reading of the document", v2_doc_closed: "what that yes did" })
  acts :linked, as: :fact, undo: ->(event, **provenance) {
    event.particulars["before"] ? DocLink.put_back(event, **provenance) : unlink(**provenance)
  }
  acts :unlinked, as: :fact, undo: ->(event, **provenance) { DocLink.put_back(event, **provenance) }

  belongs_to :watched_source, class_name: "Source", optional: true

  validates :target_code, :ref, :linked_on, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :of, ->(code) { where(target_code: Codes.parse(code) || code.to_s) }
  scope :watched, -> { where(watch: true) }

  # What this act's link took the place of, as it was; nil when it took no other's.
  attr_accessor :replaced

  class << self
    # Brain 2's `doc.linked` and `doc.unlinked`.
    def event_prefix
      "doc"
    end

    # Brain 2's `doc link`: what is certainly the same document on the same target is linked once, however it is written,
    # the newer link taking the other's place and saying what it was (`replaced`). In doubt both stay (Ref).
    def link(target:, kind:, ref:, title: nil, watch: false, prov: nil, source: nil, occurred_on: nil)
      kind, ref = kind.to_s, ref.to_s.strip
      raise refusal(:linked, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", ")) unless kind.in?(KINDS)
      raise refusal(:linked, :ref_blank, field: :ref) if Ref.unreadable?(ref)
      raise refusal(:linked, :ref_control, field: :ref) if Ref::CONTROL.match?(ref)
      raise refusal(:linked, :ref_long, field: :ref, max: REF_MAX) if ref.bytesize > REF_MAX

      attach(target:, kind:, ref:, title:, watch:, prov:, source:, occurred_on:)
    end

    # The link an event took off or replaced, as it was: on its own row (ids are never reused, AUTOINCREMENT), so its
    # earlier events still reach it, with its day, and its source as it stood on Fontes. Refused once the document was
    # linked again.
    def put_back(event, **provenance)
      before = event.particulars.fetch("before").symbolize_keys.slice(:target, :kind, :ref, :title, :watch, :watched_doc, :linked_on)
      row = event.eventable_id
      raise refusal(:linked, :linked_since, field: :ref) if !exists?(row) && standing(before[:target], before[:ref])

      attach(**before, row:, **provenance)
    end

    # The link of this very document on the record, by any spelling that is certainly its own; the exact one first, since
    # an import may bring two spellings of one document.
    def standing(target, ref)
      links = of(target).order(:id).to_a
      links.find { it.ref == ref.to_s.strip } || links.find { Ref.certainly_same?(it.ref, ref) }
    end

    # The record a link may name: one an extension holds and can see now, by its code in the current form (O-05).
    def linkable(target, verb: :linked)
      code = Codes.parse(target)
      code && Brain::Extensions.find_record(code) ? code : raise(refusal(verb, :target_missing, field: :target, value: target.to_s))
    end

    # A document's name or ref as one line of a page: an agent's text, so no control, line break of any kind or bidi
    # override in it writes a line of its own in a dialog or a toast, nor turns the words around it.
    def one_line(text)
      AgentText::Cleaning.line(text).truncate(LABEL_MAX)
    end

    # What an unlink's undo, or a link's, asks of a link that is gone from the page.
    def unlink(**)
      raise refusal(:unlinked, :gone)
    end

    private
      # Links the document, on the row an undo names (`row`) or on one of its own.
      def attach(target:, kind:, ref:, title: nil, watch: false, watched_doc: nil, linked_on: nil, row: nil, prov: nil, source: nil, occurred_on: nil)
        target = linkable(target)
        watched_doc = watch ? watched_doc || watched_doc_of(kind, ref) : nil

        transaction do
          require_owner_gate(:linked, :watch_owner_only) if watched_doc
          link = (find_by(id: row) if row) || standing(target, ref) || new(id: row, target_code: target)
          link.keep_owner_word(ref)
          before = link.state if link.persisted?
          left = link.watched_source unless watched_doc

          link.update!(ref:, kind:, title: title.to_s.strip.presence, watch: watched_doc.present?,
            linked_on: link.linked_on || linked_on || occurred_on || Current.today,
            watched_source: (link.watched_source || (reading(ref) unless row) || Source.watch_document(watched_doc, link: target, again: row.present?, prov:, source:) if watched_doc))
          left&.release(link: target, prov:, source:)
          link.replaced = before unless before == link.state
          link.track_event :linked, prov:, source:, occurred_on:, particulars: { before:, after: link.state }.compact
          link
        end
      end

      # The source on Fontes that already reads this very document, under whatever key: one a link watches it by, or was
      # last watched by. Brain 2 named its own by the record (`playbook-proc-0003`), so the document's id alone misses it.
      def reading(ref)
        watched.includes(:watched_source).find { it.watched_source && Ref.certainly_same?(it.ref, ref) }&.watched_source ||
          Source.find_by(kind: Source::WATCHED_KIND, key: keys_that_read(ref))
      end

      def keys_that_read(ref)
        states = Event.where(action: %w[ doc_linked doc_unlinked ]).where("json_extract(particulars, '$.before.watched_doc') IS NOT NULL")
          .order(id: :desc).map { it.particulars["before"] }
        states.select { Ref.certainly_same?(it["ref"], ref) }.map { it["watched_doc"] }.uniq
      end

      def watched_doc_of(kind, ref)
        raise refusal(:linked, :watch_kind, field: :watch, kinds: WATCH_KINDS.join(", ")) unless kind.in?(WATCH_KINDS)
        Ref.drive_id(ref) || raise(refusal(:linked, :watch_drive, field: :ref, value: one_line(ref)))
      end
  end

  # Brain 2's `doc unlink`. Its inverse is linking it again, and like the link it needs the record's extension on (O-05).
  def unlink(prov: nil, source: nil, occurred_on: nil)
    self.class.linkable(target_code, verb: :unlinked)

    transaction do
      # As it stands now, not as the caller read it: a link another call took off meanwhile is not taken off twice.
      lock!
      refuse_over_owner(:unlinked, :owner_linked) if !Current.owner_voice? && OwnerWord.new(target_code, ref).against_changing?(self)
      watched = watched_source

      track_event :unlinked, prov:, source:, occurred_on:, particulars: { before: state }
      destroy!
      watched&.release(link: target_code, prov:, source:)
    end
  end

  # The owner took its source off Fontes (Source#remove): the link stays, watching nothing. Its own change, with its own
  # undo, never a part of the undo that may have brought it.
  def stop_watching(prov: nil, source: nil)
    before = state
    update!(watch: false, watched_source: nil)
    Current.set(undoing: nil) { track_event :linked, prov:, source:, particulars: { before:, after: state } }
  end

  # Nobody but the owner links back what he took off, nor changes the link he made (OwnerWord): they ask him, or bring his
  # words. `ref` is how the link would name the document from now on.
  def keep_owner_word(ref)
    if !Current.owner_voice? && (against = OwnerWord.new(target_code, ref).against_linking((self if persisted?)))
      refuse_over_owner(:linked, against)
    end
  end

  # What a page, a dialog or a toast calls the document: its title when there is one to read, or where it is.
  def label
    self.class.one_line(Ref.unreadable?(title) ? ref : title)
  end

  # What a toast calls a link that left: its title, and where it was.
  def self.name_of(state)
    [ state[:title], state[:ref] ].reject { Ref.unreadable?(it) }.map { one_line(it).truncate(TOAST_MAX) }.join(" · ")
  end

  # What the events record as its state.
  def state
    { target: target_code, kind:, ref:, title:, watch:, watched_doc: watched_source&.key, linked_on: linked_on.iso8601 }.compact
  end
end
