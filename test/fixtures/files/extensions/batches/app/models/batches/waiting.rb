module Batches
  # The test-only Revisão kind's items (P2-12): one batch waiting for the owner to look at it.
  module Waiting
    def self.call
      [ Brain::Extensions::ReviewItem.new(code: "BATCH-0003", title: "Conferir a fornada de broa",
        why: "A broa saiu mais escura que o normal.", effect: "Marca a fornada como conferida.", prov: "observado") ]
    end
  end
end
