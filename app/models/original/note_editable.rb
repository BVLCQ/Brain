# Editar a nota (Brain 2's `note.edit`, P3-16c): a quick note he wrote may say something else while it waits in the inbox and no agent
# has read it. The original keeps its code, the time it arrived and its history. What is written is never written over (ADR-0006): the new
# text is a file of its own, the original points at it, and the one before stays whole beside it, which is what Desfazer goes back to.
#
# It is his act: an agent brings it with his words, and one alone, or a run with nobody there, changes nothing he wrote.
module Original::NoteEditable
  extend ActiveSupport::Concern

  # The runs whose agent reads the inbox.
  READERS = [ InboxDump::KIND, AutoSync::KIND ].freeze

  included do
    acts :note_edited, as: :owner_act, undo: ->(event, **provenance) { put_note_back(event, **provenance) }
  end

  class_methods do
    # Desfazer is not offered on an edit that could not go back (Event.held_up).
    def undo_held_up(events, **)
      events.select { it.action.original_note_edited? && it.eventable.note_kept(it).nil? }
    end
  end

  # Answers whether anything changed. `read_version` is the file's sha256 when he opened it (`note_version`): a text written over one he did not
  # see is refused, from another tab or from an agent.
  def edit_note(text:, read_version: nil, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:note_edited, :note_owner_only)
    text = self.class.note_body(text.to_s.gsub("\r\n", "\n"))
    refuse_to(:note_edited, :note_text_blank, field: :text) if text.blank?

    self.class.on_disk(StringIO.new(text)) do |whole|
      transaction do
        lock!
        refuse_note_edit
        refuse_to(:note_edited, :note_changed_since) if read_version.present? && read_version != note_version

        if text != self.class.note_body(note_text.gsub("\r\n", "\n"))
          point_note_at(note_file(text, whole), sha256: Digest::SHA256.hexdigest(text), prov:, source:, occurred_on:)
        end
      end
    end
  end

  # Why the note cannot be edited now, as the key of its refusal, or nil.
  def note_locked
    if !quick_note? then :not_a_note
    elsif !inbox? then :note_not_in_inbox
    elsif read_by_agent? then :note_read
    elsif READERS.any? { Run.at_work(it) } then :note_being_read
    elsif note_text.nil? then :note_file_changed
    end
  end

  # A text he or an agent wrote in Brain, and not a file that was brought in.
  def quick_note?
    kind == "notes" && origin == "enviado"
  end

  # The note as it is in its file, or nil when the file is gone, was changed by hand or is no text.
  def note_text
    file.download.force_encoding(Encoding::UTF_8).then { it if it.valid_encoding? } if file_whole?
  end

  def note_version = sha256

  # The file an edit's undo goes back to, or nil when it cannot: the note may not change any more, that file is gone, or its text came
  # in again since and is another original (E-16).
  def note_kept(event)
    before = event.particulars["before"]
    blob = ActiveStorage::Blob.find_by(id: before["file"])

    blob if note_locked.nil? && blob&.service&.exist?(blob.key) && self.class.stored_sha256(blob.key) == before["sha256"] && !self.class.exists?(sha256: before["sha256"])
  end

  private
    # Every edit is his word, so what may take one back is Event#undo's to say (D-11).
    def put_note_back(event, prov: nil, source: nil, occurred_on: nil)
      transaction do
        lock!
        refuse_note_edit
        sha256 = event.particulars.dig("before", "sha256")
        refuse_note_taken(sha256)
        blob = note_kept(event) || refuse_to(:note_edited, :note_file_gone)
        point_note_at(blob, sha256:, prov:, source:, occurred_on:)
      end
    end

    def refuse_note_edit
      note_locked&.then { refuse_to(:note_edited, it) }
    end

    def refuse_note_taken(sha256)
      self.class.where(sha256:).pick(:code)&.then { refuse_to(:note_edited, :note_text_taken, field: :text, other: it) }
    end

    # An artifact, or a fact that names the note as its source: what they say rests on the words it has.
    def read_by_agent?
      artifact.present? || Original::Listing::FACT_MODELS.any? { it.exists?(source: code) }
    end

    def note_file(text, whole)
      sha256 = Digest::SHA256.hexdigest(text)
      refuse_note_taken(sha256)
      filename = self.class.note_filename(text, captured_at)
      key = self.class.browsable_key(filename:, kind:, captured_at:, sha256:)

      ActiveStorage::Blob.build_after_unfurling(key:, io: StringIO.new(text), filename:).tap do |blob|
        Original::Shelf.place(whole, key).then { Original::Shelf.flush_folders_of(it) }
        blob.save!
      end
    end

    # The one place an original's file is another (Original::KeptFile refuses the rest), so its digest, which is read-only, goes with it.
    def point_note_at(blob, sha256:, **said)
      before = note_state
      file_attachment.update!(blob:)
      self.class.where(id:).update_all(sha256:)
      reload.touch
      track_event :note_edited, particulars: { before:, after: note_state }, **said
    end

    def note_state = { file: file.blob.id, filename: file.filename.to_s, sha256: }
end
