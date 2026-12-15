module Batches
  # A batch out of the oven (`BATCH-0001`), numbered and recorded like any Core record.
  class Batch < Brain::Extensions::Record
    def self.bake(title:, prov: nil, source: nil)
      transaction do
        create!(title:).tap { it.track_event :baked, particulars: { title: }, prov:, source: }
      end
    end
  end
end
