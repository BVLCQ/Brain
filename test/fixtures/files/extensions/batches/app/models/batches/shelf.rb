module Batches
  # The batches on the shelf, for the test-only page, its records and the goal tab (P2-12). Fixed, so the page needs
  # no table of its own.
  module Shelf
    Loaf = Data.define(:code, :title, :oven)

    LOAVES = [
      Loaf.new(code: "BATCH-0001", title: "Pão de queijo", oven: "forno 1"),
      Loaf.new(code: "BATCH-0002", title: "Broa de milho", oven: "forno 2")
    ].freeze

    # The shelf for a page or a goal, or the batch a record's code names (nil when none does).
    def self.call(code)
      if code.nil? || code.start_with?("GOAL-")
        LOAVES
      else
        LOAVES.find { it.code == code }
      end
    end
  end
end
