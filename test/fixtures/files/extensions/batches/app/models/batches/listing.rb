module Batches
  # The `batches.list` command's class (P3-02): the batches on the shelf, the first `limit` of them.
  class Listing
    def self.call(params)
      { "batches" => Batch.order(:code).limit(params["limit"] || 10).map { { "code" => it.code, "title" => it.title } } }
    end
  end
end
