module Batches
  # The reader of the extension's own resource (P4-12): the notes of the shelf, at `brain://batches/notas`, served by
  # the Core's table while the extension is on. The text carries the separators a reader or a terminal could act on,
  # which the resource serves whole: what the extension wrote is what the agent reads.
  class Notes
    TEXT = "As fornadas do dia.\u2028entre linhas\u2029e no fim\u0085"

    def self.call
      TEXT
    end
  end
end
