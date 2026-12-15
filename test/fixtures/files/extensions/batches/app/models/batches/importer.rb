module Batches
  # Writes Brain 2's batches (spec/09): each `batch.baked` record becomes a Batch, with the provenance it had.
  class Importer
    def self.call(records)
      records.each { Batch.bake(title: it.data["title"], prov: it.prov, source: it.source) }
    end
  end
end
