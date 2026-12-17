module Batches
  # The `batches.bake` command's class (P3-02): the Core calls it with the checked params.
  class Bake
    def self.call(params)
      batch = Batch.bake(title: params["title"], prov: params["prov"], source: params["source"])
      { "code" => batch.code, "title" => batch.title }
    end
  end
end
