require_relative "memory_eval"

# The development Hindsight a live eval asks (P5-10i): it is given the eval's documents, asked, and emptied again. The bank
# is the one a checkout's development Brain uses, so a server that holds anything else is refused and left as it is; what a
# killed run left is the eval's own, and starts over.
class MemoryEval::Server
  class Occupied < StandardError; end

  def initialize(client)
    @client = client
    @provider = Hindsight::Provider.new(client:)
  end

  def with_documents
    empty
    begin
      fill
      yield
    ensure
      empty
    end
  end

  private
    # Before anything is deleted, at the start and again at the end: a development Brain may have written meanwhile.
    def refuse_another_memory
      others = other_documents + @provider.mental_models.map(&:id) + other_references
      others << "a fact of no document" if others.empty? && @provider.facts("memory") > memory.size
      raise Occupied, "The development Hindsight holds a memory that is not the eval's (#{others.first(3).join(", ")}): it was left as it is." if others.any?
    end

    # The demo gives the same codes to other documents, so a code says nothing: the text does.
    def other_documents
      @provider.bank_documents("memory").reject { |code| sent?(memory, code, @client.document("brain", code)&.fetch("original_text", nil)) }
    end

    # The knowledge bank lists no text, and its search answers with it. What the search does not answer with is not known to be the eval's.
    def other_references
      held = @provider.knowledge_listing("knowledge").map { it["document_id"] }
      return [] if held.empty?

      texts = @client.search_knowledge("brain-knowledge", reference.sole.content.lines.first.strip)["results"].to_h { [ it["document_id"], it["text"] ] }
      held.reject { sent?(reference, it, texts[it]) }
    end

    def sent?(documents, code, text) = documents.any? { it.code == code && it.content == text }

    # As P0-05 sent them: the same bank settings, bodies and tags, stored before the answer comes back.
    def fill
      @client.upsert_bank("brain", name: "Forno & Farinha (demo)", retain_extraction_mode: "chunks", enable_observations: false)
      @client.retain("brain", memory.map { { content: it.content, document_id: it.code, tags: it.tags } })
      @client.create_knowledge_bank("brain-knowledge")
      @client.ingest_knowledge("brain-knowledge", reference.map { { document_id: it.code, filename: "#{it.code}.md", text: it.content, tags: it.tags } })
    end

    def empty
      refuse_another_memory
      @provider.delete_bank("memory")
      reference.each { @provider.forget(it.code, bank: "knowledge") }
    end

    def memory = MemoryEval.documents.reject(&:reference)
    def reference = MemoryEval.documents.select(&:reference)
end
