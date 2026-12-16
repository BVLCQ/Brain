module Batches
  # The oven, for the test-only Início block and settings panel (P2-12).
  module Oven
    State = Data.define(:temperature, :next_batch)

    def self.call
      State.new(temperature: 220, next_batch: "Broa de milho")
    end
  end
end
