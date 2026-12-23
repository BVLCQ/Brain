# A source as it came in (`SRC-0042`; C-02, ADR-0006): a meeting transcript, a document, a snapshot an agent saved, an
# owner's note. Its file lives in Active Storage, on the Disk service under the data directory, in a folder by year and
# month (P-05, Original::Browsable), and is never replaced: the same bytes are one original (E-16). It waits in the inbox
# until the agent writes its artifact and marks it processed, or until someone discards it with a reason (spec/07 §2).
class Original < ApplicationRecord
  include Codeable, Eventable, Memorable, Refusable
  include Browsable, Classifiable, Discardable, Droppable, Processable, Restorable, Snapshottable, Transcribable

  self.code_prefix = "SRC"

  STATUSES = %w[ inbox processed descartado ].freeze

  # How it came into Brain (E-16): the owner sent it, the drop copied or moved it, or an agent snapshotted it.
  ORIGINS = %w[ enviado copiado movido instantaneo ].freeze

  acts :captured, as: :fact, undo: ->(event, **provenance) {
    keep_what_the_owner_did(event, :discarded)

    if moved?(event)
      move_back(event, **provenance)
    else
      discard(reason: event.undo_reason, **provenance)
    end
  }

  # An original is never destroyed by the domain, so nothing purges its file with it.
  has_one_attached :file, dependent: false
  has_one :artifact, dependent: :restrict_with_exception

  has_search index: :searchable, async: false, serializer: :search_document

  attr_readonly :sha256, :key, :content_hash, :origin

  validates :status, inclusion: { in: STATUSES }
  validates :origin, inclusion: { in: ORIGINS }
  validates :captured_at, :sha256, presence: true
  validate :file_attached
  validate :file_kept, on: :update

  class << self
    # Brain 2's inbox drop and `seed folder` (E-16): the file is stored as it is, in its year and month's folder, and
    # bytes Brain already has find the original that has them, which comes back unchanged and records nothing; if its
    # own file is missing or was cut, these bytes are stored for it (Restorable). New bytes are whole on the disk before
    # the row that names them commits, so a save that fails leaves no original (apps/brain #86). The kind comes from the
    # name unless the caller read the content and knows better.
    def capture(io:, filename:, kind: nil, captured_at: nil, reference: false, extracted_text: nil, key: nil, content_hash: nil,
      origin: "enviado", prov: "doc", source: nil)
      kind = kind.nil? ? classify(filename) : known_kind(:captured, kind)
      captured_at ||= Current.time
      sha256 = sha256_of(io)

      if (existing = find_by(sha256:))
        existing.with_whole_file(io)
      else
        store_first(io) do |whole|
          file_key = browsable_key(filename:, kind:, captured_at:, sha256:)
          file = ActiveStorage::Blob.build_after_unfurling(key: file_key, io:, filename:)
          Original::Shelf.place(whole, file_key)
          create_captured(kind:, captured_at:, sha256:, reference:, extracted_text:, key:, content_hash:, origin:, file:, prov:, source:)
        end
      end
    rescue ActiveRecord::RecordNotUnique
      # Another capture of the same bytes got there first, and its file is read before anyone is told it is stored.
      find_by!(sha256:).with_whole_file(io)
    end

    # What the owner is told of an undo: each moved file that did not go back to its place, why, and the original that
    # has its copy.
    def not_returned(events)
      events.select { it.particulars["move_back_refused"] }
        .map { { "path" => it.particulars["move_back_refused"], "why" => it.particulars["move_back_reason"], "code" => it.code } }
    end

    private
      def create_captured(particulars: {}, prov: nil, source: nil, **attributes)
        transaction do
          create!(**attributes).tap do |original|
            original.track_event :captured, prov:, source:, particulars: original.state.merge(particulars)
          end
        end
      end

      def sha256_of(io)
        digest = Digest::SHA256.new
        while (chunk = io.read(1.megabyte))
          digest << chunk
        end
        io.rewind
        digest.hexdigest
      end
  end

  # ADR-0006 §3: the file an original was captured with is the one it keeps.
  def file
    super.extend(KeptFile)
  end

  # The agent's extraction of this original in one call (spec/07 §2 step 5, `brain_inbox.artifact_write`): the artifact,
  # with its people and plan nodes, and the text the agent transcribed when Brain could not read the file (N-11), in one
  # transaction, so a refusal of any part leaves none of them. Only while the original waits in the inbox: one processed or
  # discarded goes back to the inbox first. A block runs inside the same transaction, after the artifact (the facts that
  # ride in the call, Brain::Commands::Facts).
  def write_artifact(text: nil, prov: nil, source: nil, **artifact)
    raise Artifact.refusal(:written, :original_not_in_inbox, original: code) unless inbox?

    # Whether the file holds words of its own is settled before the transaction: reading a PDF can take seconds, and
    # SQLite's write lock is not held meanwhile (the read is kept, Original::Text::PDF_TEXTS).
    Original::Text.new(self).own_text? unless text.nil?

    transaction do
      transcribe(text, prov:, source:) unless text.nil?
      Artifact.write(original: self, prov:, source:, **artifact).tap { yield it if block_given? }
    end
  end

  # What the events record of the original.
  def state
    { kind:, captured_at: captured_at&.iso8601, sha256:, filename: file.filename&.to_s, key:, reference:, memory_bank:, origin: }.compact
  end

  # What search finds it by: its file's name and the text extracted from it (spec/02 §5).
  def search_document
    { code:, title: file.filename&.to_s, content: extracted_text }
  end

  private
    # What the owner did, an agent alone or an unattended run never changes back, through no undo and no undo of one (his
    # ruling of 2026-12-22, apps/brain #70). Every inverse of an original asks this first; an agent still undoes its own.
    def keep_what_the_owner_did(event, verb)
      require_owner_gate(verb, :undo_owner_only) if event.by_owner?
    end

    def file_attached
      errors.add(:file, :blank) unless attachment_changes["file"] || file.attached?
    end

    # Replacing the file goes through a save; detaching and purging go through Original::KeptFile.
    def file_kept
      errors.add(:file, :immutable) if attachment_changes.key?("file")
    end
end
