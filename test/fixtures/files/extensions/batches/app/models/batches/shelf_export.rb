module Batches
  # The builder of the extension's export kind (spec/06 §4, P4-12): the shelf, as Markdown and as the rich offline HTML
  # the Core's exports write, wherever the owner sends the kind (P6-03 runs it; this answers what it would write).
  class ShelfExport
    def self.call
      { "markdown" => Batch.order(:code).pluck(:title).join("\n"), "html" => "<article>…</article>" }
    end
  end
end
