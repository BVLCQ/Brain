# An original that came from a file of this machine (E-16, P3-12): the drop that copies files and folders into Brain
# (Original::Drop), and the row each copy gets.
module Original::Droppable
  extend ActiveSupport::Concern

  class_methods do
    # The owner's drop of `paths`, answered as the Drop that did it.
    def drop(paths:, **provenance)
      Original::Drop.new(paths:).record(**provenance)
    end

    # The original of a verified copy, with where its file was put. Its day is the file's own, as Brain 2's folder import
    # had it.
    def capture_copy(copy, prov: nil, source: nil)
      entry = copy.entry
      kind, captured_at = classify(entry.name), entry.mtime
      key = browsable_key(filename: entry.name, kind:, captured_at:, sha256: copy.sha256)
      stored = copy.place(key)

      original = create_captured(kind:, captured_at:, sha256: copy.sha256, origin: "copiado", file: copy.blob(key), prov:, source:)
      [ original, stored ]
    end
  end
end
