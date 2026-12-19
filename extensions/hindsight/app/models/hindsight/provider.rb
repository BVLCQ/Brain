module Hindsight
  # Hindsight as Brain's memory provider (spec/05 §2, spec/11 §3): the Core's two banks are Hindsight's `brain`, where
  # facts are drawn from what is retained, and `brain-knowledge`, a knowledge bank that keeps reference documents as
  # written (H-04). Memory::Sync hands it documents; it reaches the server only through Hindsight::Client.
  #
  # The memory bank is created on first use with the settings P0-05 verified for embed mode (chunks, no observations);
  # P5-04 sets them for full mode. Retains to it are asynchronous: a store answers with its operation, and a document
  # the bank holds as it was sent (its text and tags) is done, while one it lacks, or holds only in an older version, is
  # pending as long as the bank has operations pending, and failed after. Knowledge is ingested at once.
  #
  # In full mode the Core also asks it to reflect and to keep the mental models of its catalog (P5-07): both are the
  # memory bank's, written by the server's LLM.
  class Provider
    BANKS = { "memory" => "brain", "knowledge" => "brain-knowledge" }.freeze
    BANK_NAME = "Brain"

    Recollection = Brain::Extensions::MemoryProvider::Recollection
    Reflection = Brain::Extensions::MemoryProvider::Reflection
    MentalModel = Brain::Extensions::MemoryProvider::MentalModel
    Unavailable = Brain::Extensions::MemoryProvider::Unavailable

    # When the server writes a mental model's page again (Brain 2's Fase 8): only when asked, from the facts added since
    # the last page, and at most once a day, so a refresh asked twice spends the owner's key once.
    MENTAL_MODEL_TRIGGER = { mode: "delta", refresh_after_consolidation: false, min_refresh_interval_seconds: 24 * 3600 }.freeze

    # The server did not answer at all: still the contract's Unavailable, told apart only so a check can say it in words.
    class Unreachable < Unavailable; end

    # The test document of the runtime's verify sequence (spec/05 §1): stored, recalled by its word, and deleted.
    PROBE_ID = "BRAIN-VERIFY"
    PROBE_WORD = "verificacao-do-brain"

    # The label each bank's results carry (spec/05 §4); the Core's router labels each result again from the record its
    # code names, when it has one.
    LABELS = { "memory" => "[observado]", "knowledge" => "[doc]" }.freeze

    class << self
      def recall(question, bank:, limit:)
        new.recall(question, bank:, limit:)
      end

      def store(documents, bank:)
        new.store(documents, bank:)
      end

      def status(queued, bank:)
        new.status(queued, bank:)
      end

      def forget(id, bank:)
        new.forget(id, bank:)
      end

      # The container's variables for the setup (Environment); the Core fills in the keys.
      def environment(setup)
        Environment.new(setup).variables
      end

      # One check of the runtime's verify sequence, against the server the Core's runtime started at `server`.
      def check(name, server:)
        new(client: Client.new(base_url: server)).check(name)
      end

      # The hosted decider's verdict on the question (Decider, P5-08).
      def decide(question)
        Hindsight::Decider.new.decide(question)
      end

      def reflect(question)
        new.reflect(question)
      end

      def mental_models
        new.mental_models
      end

      def mental_model(id)
        new.mental_model(id)
      end

      def keep_mental_model(spec)
        new.keep_mental_model(spec)
      end

      def forget_mental_model(id)
        new.forget_mental_model(id)
      end

      def refresh_mental_model(id)
        new.refresh_mental_model(id)
      end
    end

    # The server is where the Core's runtime started it (P5-01).
    def initialize(client: Client.new(base_url: Brain::Extensions.memory_server_url))
      @client = client
    end

    # In the server's order. The score is the semantic similarity the memory bank gives each result (the Core's
    # abstention threshold reads it, spec/05 §4); the knowledge bank's search gives none, so its results carry nil and
    # keep the server's order.
    def recall(question, bank:, limit:)
      results_of(question, bank).first(limit).map do |result|
        Recollection.new(bank:, code: result["document_id"], label: LABELS.fetch(bank), excerpt: result["text"], score: semantic_score(result))
      end
    end

    def store(documents, bank:)
      if bank == "knowledge"
        ingest(documents)
      else
        retain(documents)
      end
    end

    def status(queued, bank:)
      if bank == "knowledge"
        queued.keys.index_with { "done" }
      else
        pending = reachable { @client.stats(BANKS.fetch(bank)) }["pending_operations"].to_i.positive?
        queued.to_h { |id, document| [ id, held?(id, document) ? "done" : (pending ? "pending" : "failed") ] }
      end
    end

    # A document the bank no longer holds is already forgotten.
    def forget(id, bank:)
      reachable { bank == "knowledge" ? @client.forget_knowledge(BANKS.fetch(bank), id) : @client.forget(BANKS.fetch(bank), id) }
      true
    rescue Client::Failed => error
      missing?(error) ? true : raise
    end

    # The memory bank's answer, written by the server's LLM. Brain 2 read `text`, or `answer` on older servers. A bank
    # that does not exist yet has nothing to answer from.
    def reflect(question)
      answer = reachable { @client.reflect(BANKS.fetch("memory"), question) }

      Reflection.new(text: answer["text"].presence || answer["answer"])
    rescue Client::Failed => error
      missing?(error) ? Reflection.new(text: "") : raise
    end

    def mental_models
      held = reachable { @client.mental_models(BANKS.fetch("memory")) }
      Array(held["items"]).map { mental_model_of(it) }
    rescue Client::Failed => error
      missing?(error) ? [] : raise
    end

    def mental_model(id)
      reachable { @client.mental_model(BANKS.fetch("memory"), id) }&.then { mental_model_of(it) }
    end

    # A model the bank already holds (409) is kept as it is: another sync may have created it a moment before. The bank
    # is created first when missing, as a store creates it.
    def keep_mental_model(spec)
      bank = BANKS.fetch("memory")
      prepare_memory_bank(bank)
      reachable do
        @client.create_mental_model(bank, id: spec.id, name: spec.name, source_query: spec.source_query, tags: spec.tags, trigger: MENTAL_MODEL_TRIGGER)
      end
      true
    rescue Client::Failed => error
      error.status == 409 ? false : raise
    end

    def forget_mental_model(id)
      reachable { @client.delete_mental_model(BANKS.fetch("memory"), id) }
      true
    rescue Client::Failed => error
      missing?(error) ? true : raise
    end

    def refresh_mental_model(id)
      reachable { @client.refresh_mental_model(BANKS.fetch("memory"), id) }
      true
    end

    # Raises Unavailable with the cause when the check fails (MemoryProvider::CHECKS): the server is healthy, the memory
    # bank is there (created when missing), the test document is stored at once, recalled by its word, and deleted.
    def check(name)
      case name.to_s
      when "health" then healthy? || raise(Unavailable, I18n.t("hindsight.checks.unhealthy"))
      when "bank" then prepare_memory_bank(BANKS.fetch("memory"))
      when "store" then reachable { @client.retain(BANKS.fetch("memory"), [ probe ], async: false) }
      when "recall" then recalled_probe? || raise(Unavailable, I18n.t("hindsight.checks.not_recalled"))
      when "forget" then forget(PROBE_ID, bank: "memory")
      else raise ArgumentError, "no check #{name.inspect}"
      end
      true
    rescue Unreachable
      raise Unavailable, I18n.t("hindsight.checks.unreachable")
    rescue Client::Failed => error
      raise Unavailable, I18n.t("hindsight.checks.failed", status: error.status)
    end

    private
      def healthy?
        answer = reachable { @client.health }
        answer["status"] == "healthy" && answer["database"] == "connected"
      end

      def probe
        { content: I18n.t("hindsight.checks.probe", word: PROBE_WORD), document_id: PROBE_ID, tags: [ "tipo:verificacao" ] }
      end

      def recalled_probe?
        results_of(PROBE_WORD, "memory").any? { it["document_id"] == PROBE_ID }
      end

      # A bank that does not exist yet holds nothing to recall.
      def results_of(question, bank)
        answer = reachable do
          bank == "knowledge" ? @client.search_knowledge(BANKS.fetch(bank), question) : @client.recall(BANKS.fetch(bank), question)
        end

        answer.fetch("results", [])
      rescue Client::Failed => error
        missing?(error) ? [] : raise
      end

      def semantic_score(result)
        score = result.dig("scores", "semantic") if result["scores"].is_a?(Hash)
        score.to_f if score.is_a?(Numeric)
      end

      def retain(documents)
        bank = BANKS.fetch("memory")
        prepare_memory_bank(bank)
        answer = reachable { @client.retain(bank, documents.map { { content: it.content, document_id: it.id, tags: it.tags } }, async: true) }

        documents.to_h { [ it.id, answer["operation_id"] ] }
      end

      def prepare_memory_bank(bank)
        reachable { @client.stats(bank) }
      rescue Client::Failed => error
        raise unless missing?(error)

        reachable { @client.upsert_bank(bank, name: BANK_NAME, retain_extraction_mode: "chunks", enable_observations: false) }
      end

      def ingest(documents)
        bank = BANKS.fetch("knowledge")
        items = documents.map { { document_id: it.id, filename: "#{it.id}.md", text: it.content, tags: it.tags } }

        ingest_into(bank, items)
        documents.to_h { [ it.id, nil ] }
      end

      def ingest_into(bank, items)
        reachable { @client.ingest_knowledge(bank, items) }
      rescue Client::Failed => error
        raise unless missing?(error)

        reachable { @client.create_knowledge_bank(bank) }
        reachable { @client.ingest_knowledge(bank, items) }
      end

      # A store replaces the document under the same id, so an older copy is not the one sent: the bank holds what was
      # sent only when its text and tags match. With no document to match, any copy will do.
      def held?(id, document)
        held = reachable { @client.document(BANKS.fetch("memory"), id) }

        held.present? && (document.nil? || (held["original_text"] == document.content && Array(held["tags"]).sort == document.tags))
      end

      def reachable
        yield
      rescue Client::Unavailable => error
        raise Unreachable, error.message
      end

      def missing?(error)
        error.status == 404
      end

      def mental_model_of(held)
        MentalModel.new(id: held["id"], name: held["name"], content: held["content"], refreshed_at: time_of(held["last_refreshed_at"]),
          refresh_failed: held["last_refresh_failed_at"].present?)
      end

      def time_of(value)
        Time.iso8601(value) if value.is_a?(String)
      rescue ArgumentError
        nil
      end
  end
end
