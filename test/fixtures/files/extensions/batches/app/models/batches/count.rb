module Batches
  # The routine of the round (P4-12): the count of the shelf, answered as the extension, inside its own command (R5).
  # Auto-sync runs it after the agent's step; what it answered last is kept here only for the tests to see.
  class Count
    RUNS = []

    def self.call
      count = Batch.count
      RUNS << count
      { "count" => count }
    end
  end
end
