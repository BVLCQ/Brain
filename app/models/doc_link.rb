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
  # The longest ref a link takes (spec/03: every string has a cap).
  REF_MAX = 2_000
  # How much of it a page's line, a dialog's title or a toast shows.
  LABEL_MAX = 200

  # Brain 2's watch.DRIVE_ID_RE and DRIVE_URL_RE.
  DRIVE_ID = /\A[A-Za-z0-9_-]{10,}\z/
  DRIVE_URL = %r{/(?:d|folders)/([A-Za-z0-9_-]{10,})|[?&]id=([A-Za-z0-9_-]{10,})}

  # Linking again over a link puts the one it replaced back; unlinking is undone by linking it again.
  acts :linked, as: :fact, undo: ->(event, **provenance) {
    event.particulars["before"] ? DocLink.put_back(event, **provenance) : unlink(**provenance)
  }
  acts :unlinked, as: :fact, undo: ->(event, **provenance) { DocLink.put_back(event, **provenance) }

  belongs_to :watched_source, class_name: "Source", optional: true

  validates :target_code, :ref, :linked_on, presence: true
  validates :kind, inclusion: { in: KINDS }

  scope :of, ->(code) { where(target_code: Codes.parse(code) || code.to_s) }
  scope :watched, -> { where(watch: true) }

  class << self
    # Brain 2's `doc.linked` and `doc.unlinked`.
    def event_prefix
      "doc"
    end

    # Brain 2's `doc link`: the same ref on the same target is linked once, the newer link taking its place.
    def link(target:, kind:, ref:, title: nil, watch: false, prov: nil, source: nil, occurred_on: nil)
      attach(target:, kind:, ref:, title:, watch:, prov:, source:, occurred_on:)
    end

    # The link an event took off or replaced, as it was: on its own row (ids are never reused, AUTOINCREMENT), so its
    # earlier events still reach it, and its source as it stood on Fontes. Refused once the document was linked again.
    def put_back(event, **provenance)
      before = event.particulars.fetch("before").symbolize_keys.slice(:target, :kind, :ref, :title, :watch)
      standing = find_by(target_code: before[:target], ref: before[:ref])
      raise refusal(:linked, :linked_since, field: :ref) if standing && standing.id != event.eventable_id

      attach(**before, row: event.eventable_id, **provenance)
    end

    # A document's name or ref as one line of a page: an agent's text, so no control, line break of any kind or bidi
    # override in it writes a line of its own in a dialog or a toast, nor turns the words around it.
    def one_line(text)
      AgentText.new(text, tags: {}).line.truncate(LABEL_MAX)
    end

    # A Drive document's id, from its URL or the id itself (watch.drive_doc_id); nil when the ref is not one.
    def drive_id(ref)
      if (match = DRIVE_URL.match(ref.to_s))
        match[1] || match[2]
      elsif DRIVE_ID.match?(ref.to_s.strip)
        ref.to_s.strip
      end
    end

    private
      # Links the document, on the row an undo names (`row`) or on one of its own.
      def attach(target:, kind:, ref:, title: nil, watch: false, row: nil, prov: nil, source: nil, occurred_on: nil)
        target = linkable(target)
        kind, ref = kind.to_s, ref.to_s.strip
        raise refusal(:linked, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", ")) unless kind.in?(KINDS)
        raise refusal(:linked, :ref_blank, field: :ref) if one_line(ref).empty?
        watched_doc = watched_doc_of(kind, ref) if watch

        transaction do
          require_owner_gate(:linked, :watch_owner_only) if watched_doc
          link = find_by(target_code: target, ref:) || new(id: row, target_code: target, ref:)
          link.keep_owner_word(:linked)
          before = link.state if link.persisted?
          left = link.watched_source unless watched_doc

          link.update!(kind:, title: title.to_s.strip.presence, watch: watched_doc.present?, linked_on: link.linked_on || occurred_on || Current.today,
            watched_source: (Source.watch_document(watched_doc, link: target, again: row.present?, prov:, source:) if watched_doc))
          left&.release(link: target, prov:, source:)
          link.track_event :linked, prov:, source:, occurred_on:, particulars: { before:, after: link.state }.compact
          link
        end
      end

      def linkable(target)
        code = Codes.parse(target)
        code && Brain::Extensions.find_record(code) ? code : raise(refusal(:linked, :target_missing, field: :target, value: target.to_s))
      end

      def watched_doc_of(kind, ref)
        raise refusal(:linked, :watch_kind, field: :watch, kinds: WATCH_KINDS.join(", ")) unless kind.in?(WATCH_KINDS)
        drive_id(ref) || raise(refusal(:linked, :watch_drive, field: :ref, value: one_line(ref)))
      end
  end

  # Brain 2's `doc unlink`. Its inverse is linking it again.
  def unlink(prov: nil, source: nil, occurred_on: nil)
    transaction do
      # As it stands now, not as the caller read it: a link another call took off meanwhile is not taken off twice.
      lock!
      keep_owner_word(:unlinked)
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

  # An agent alone, an unattended run or an extension changes nothing the owner decided here: the link he made or asked to
  # watch, or the one he took off. It asks him, or brings his words.
  def keep_owner_word(verb)
    if Current.agent_voice?
      require_owner_gate(verb, :owner_linked) if persisted? && (watch || events.order(:id).last&.by_owner?)
      require_owner_gate(verb, :owner_unlinked) if new_record? && last_word&.then { it.action == "doc_unlinked" && it.by_owner? }
    end
  end

  # What a page, a dialog or a toast calls the document: its title, or where it is.
  def label
    self.class.one_line(title).presence || self.class.one_line(ref)
  end

  # What the events record as its state.
  def state
    { target: target_code, kind:, ref:, title:, watch:, watched_doc: watched_source&.key }.compact
  end

  private
    # The last thing said of this document on this record, whichever row held it and however its address was written.
    def last_word
      Event.where(eventable_type: self.class.polymorphic_name, action: %w[ doc_linked doc_unlinked ])
        .where("COALESCE(json_extract(particulars, '$.before.target'), json_extract(particulars, '$.after.target')) = ?", target_code)
        .order(id: :desc).find { |event| same_document?((event.particulars["before"] || event.particulars["after"])["ref"]) }
    end

    # Two addresses of one Drive document (its `/edit`, its `/view`, its id alone) are the same document.
    def same_document?(other)
      other == ref || (self.class.drive_id(ref).present? && self.class.drive_id(other) == self.class.drive_id(ref))
    end
end
