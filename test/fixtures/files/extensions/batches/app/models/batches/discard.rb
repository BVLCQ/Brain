module Batches
  # The `batches.discard` command's class (P3-02).
  class Discard
    def self.call(params)
      batch = Batch.find_by!(code: params["code"])
      batch.discard(prov: params["prov"], source: params["source"])
      { "code" => batch.code }
    end
  end
end
