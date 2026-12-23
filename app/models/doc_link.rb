# A document attached to a process or an opportunity (K-02, Brain 2's `doc link` and `doc unlink`): a playbook, a
# one-pager, a spreadsheet… by its ref (a URL, a Drive id or an original's code). The target is held by its code, since
# it belongs to an extension; one only it can see while it is on is accepted. A watched link (a playbook or a one-pager
# in Drive) is a `drive-doc` source on Fontes, so it is re-read when the document changes (watch.link_playbook), and
# that source goes when no link watches it any more.
class DocLink < ApplicationRecord
  include Eventable, Refusable

  KINDS = %w[ playbook one-pager planilha artefato apresentacao pasta fontes fonte outro ].freeze
  WATCH_KINDS = %w[ playbook one-pager ].freeze
  WATCH_SOURCE_KIND = "drive-doc"
  # The longest ref a link takes (spec/03: every string has a cap).
  REF_MAX = 2_000
  # How much of it a page's line, a dialog's title or a toast shows.
  LABEL_MAX = 200

  # Brain 2's watch.DRIVE_ID_RE and DRIVE_URL_RE.
  DRIVE_ID = /\A[A-Za-z0-9_-]{10,}\z/
  DRIVE_URL = %r{/(?:d|folders)/([A-Za-z0-9_-]{10,})|[?&]id=([A-Za-z0-9_-]{10,})}

  # Linking again over a link puts the one it replaced back; unlinking is undone by linking it again.
  acts :linked, as: :fact, undo: ->(event, **provenance) {
    before = event.particulars["before"]
    before ? DocLink.link(**before.symbolize_keys.slice(:target, :kind, :ref, :title, :watch), **provenance) : unlink(**provenance)
  }
  acts :unlinked, as: :fact, undo: ->(event, **provenance) {
    DocLink.link(**event.particulars["before"].symbolize_keys.slice(:target, :kind, :ref, :title, :watch), **provenance)
  }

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
      target = linkable(target)
      kind, ref = kind.to_s, ref.to_s.strip
      raise refusal(:linked, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", ")) unless kind.in?(KINDS)
      raise refusal(:linked, :ref_blank, field: :ref) if one_line(ref).empty?
      watched_doc = watched_doc_of(kind, ref) if watch

      transaction do
        link = find_or_initialize_by(target_code: target, ref:)
        before = link.state if link.persisted?
        previous_source = link.watched_source

        link.update!(kind:, title: title.to_s.strip.presence, watch: watch.present?, linked_on: link.linked_on || occurred_on || Current.today,
          watched_source: (Source.find_or_create_by!(kind: WATCH_SOURCE_KIND, key: watched_doc) if watched_doc))
        link.release(previous_source)
        link.track_event :linked, prov:, source:, occurred_on:, particulars: { before:, after: link.state }.compact
        link
      end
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
      track_event :unlinked, prov:, source:, occurred_on:, particulars: { before: state }
      destroy!
      release(watched_source)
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

  # Drops a watched source no link watches any more (watch.unlink_playbook); a source the owner added on Fontes has no
  # link, and is never touched.
  def release(source)
    if source && !DocLink.exists?(watched_source: source)
      source.destroy!
    end
  end
end
