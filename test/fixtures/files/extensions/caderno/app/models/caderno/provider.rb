module Caderno
  # Answers every question with the same recollections, one bank at a time, as the memory contract asks.
  class Provider
    RECOLLECTIONS = {
      "memory" => [ [ "TASK-0901", "[observado]", "heitor-demo conferiu o forno às 5h", 0.92 ] ],
      "knowledge" => [ [ "DOC-0003", "[doc]", "Fermentação natural: 18 horas a 24 °C", 0.81 ] ]
    }.freeze

    def self.recall(_question, bank:, limit:)
      RECOLLECTIONS.fetch(bank).first(limit).map do |code, label, excerpt, score|
        Brain::Extensions::MemoryProvider::Recollection.new(bank:, code:, label:, excerpt:, score:)
      end
    end
  end
end
