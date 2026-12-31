# An original that came from a file of this machine (E-16, P3-12, P3-12c, P3-12d): the drop that copies or moves files and
# folders into Brain (Original::Drop, which says how a move never loses one), the row each copy gets, and the way back of a moved
# file (Original::Return).
module Original::Droppable
  extend ActiveSupport::Concern

  class_methods do
    # The owner's drop of `paths`, copied or moved, answered as the Drop that did it. The confirm gate runs the same steps
    # apart (Documents::MovesController): the plan before its ticket, the copies before its transaction.
    def drop(paths:, move: false, **provenance)
      Original::Drop.new(paths:, move:).record(**provenance)
    end

    # The files his browser sent (ActionDispatch::Http::UploadedFile), each with its day on his computer: always copies.
    def receive(files:, modified: [], **provenance)
      Original::Drop.new(received: files, modified:).record(**provenance)
    end

    # The original of a verified copy, with its file in its place. Its day is the file's own, as Brain 2's folder import
    # had it. A moved one's event keeps what gives the file back: its place, the disk that is on and whether it can take a
    # file back (`one_way`), its permissions and its time, and the mark that names it while it leaves or returns.
    def capture_copy(copy, mark: nil, volume: nil, one_way: false, prov: nil, source: nil)
      entry = copy.entry
      kind, captured_at = classify(entry.name), entry.mtime
      key = browsable_key(filename: entry.name, kind:, captured_at:, sha256: copy.sha256)
      stored = copy.place(key)
      moved = ({ moved_from: entry.path,
        moved: { mark:, mode: entry.mode.to_s(8), mtime_ns: entry.mtime_ns, volume: volume.to_h, one_way: } } if mark)

      original = create_captured(kind:, captured_at:, sha256: copy.sha256, origin: mark ? "movido" : entry.origin, file: copy.blob(key),
        particulars: moved.to_h, prov:, source:)
      [ original, stored ]
    end
  end

  # What the undo of a move does before its transaction (Event#prepare_undo): it takes the move's lock and writes the file's
  # draft, beside its place. While the file is still leaving, or another undo of it is under way, or its disk is not there,
  # this one is refused here, at once and with nothing touched.
  def prepare_undo(event)
    if moved?(event) && Current.owner_voice?
      Original::Return.new(self, event).tap do |way_back|
        way_back.prepare
        refuse_for_now(event, way_back)
      end
    end
  end

  private
    def moved?(event)
      event.action == "original_captured" && event.particulars["moved_from"].present?
    end

    # The move's inverse (ADR-0003): the file back in its place, and the original discarded with the undo's reason. It
    # writes in the owner's folders, so it asks for his voice, though a copy's undo, which only discards, does not. A file
    # that cannot go back is still discarded here; the event says why, and the answer names it (Original.not_returned).
    def move_back(event, **provenance)
      require_owner_gate(:discarded, :return_owner_only)

      way_back = event.prepared_undo || Original::Return.new(self, event)
      from, returned = event.particulars["moved_from"], way_back.place
      refuse_for_now(event, way_back)

      particulars = returned ? { moved_back: from } : { move_back_refused: from, move_back_reason: way_back.refusal.to_s }
      discard(reason: event.undo_reason, particulars:, **provenance)
    ensure
      way_back&.discard unless event.prepared_undo
    end

    def refuse_for_now(event, way_back)
      return unless way_back.for_now?

      way_back.discard
      event.refuse_undo_with(way_back.refusal)
    end
end
