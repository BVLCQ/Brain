module Encomendas
  # The routine of the round (P4-12): the day's orders packed against the batches, read through the public API as the
  # records `batches` exports (spec/11 §5.1). Auto-sync runs it after `batches`' own routine, in dependency order; what
  # it saw last is kept here only for the tests to see.
  class Pack
    RUNS = []

    def self.call
      batches = Brain::Extensions.records("batches.batch").count
      RUNS << batches
      { "orders" => 0, "batches" => batches }
    end
  end
end
