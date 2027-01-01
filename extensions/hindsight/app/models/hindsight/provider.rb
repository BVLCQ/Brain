module Hindsight
  # Hindsight as Brain's memory provider (spec/05 §2, spec/11 §3): the Core's two banks are Hindsight's `brain`, where
  # facts are drawn from what is retained, and `brain-knowledge`, a knowledge bank that keeps reference documents as
  # written (H-04). Memory::Sync hands it documents; it reaches the server only through Hindsight::Client.
  #
  # The memory bank is created on first use with the settings P0-05 verified for embed mode (chunks, no observations), and the Core
  # says when it has another mode's (`settle_bank`, P5-13, BankSettings). Retains to it are asynchronous: a store answers with its operation, and a document
  # the bank holds as it was sent (its text and tags) is done, while one it lacks, or holds only in an older version, is
  # pending as long as the bank has operations pending, and failed after. Knowledge is ingested at once.
  #
  # In full mode the Core also asks it to reflect and to keep the mental models of its catalog (P5-07): both are the
  # memory bank's, written by the server's LLM.
  class Provider
    BANKS = { "memory" => "brain", "knowledge" => "brain-knowledge" }.freeze
    # The two by the name the Core gave the first, or Brain's own names for them.
    BANKS_NAMED = ->(bank) { bank ? { "memory" => bank, "knowledge" => "#{bank}-knowledge" } : BANKS }
    BANK_NAME = "Brain"

    Recollection = Brain::Extensions::MemoryProvider::Recollection
    Reflection = Brain::Extensions::MemoryProvider::Reflection
    MentalModel = Brain::Extensions::MemoryProvider::MentalModel
    Usage = Brain::Extensions::MemoryProvider::Usage
    UsageLog = Brain::Extensions::MemoryProvider::UsageLog
    Price = Brain::Extensions::MemoryProvider::Price
    Unavailable = Brain::Extensions::MemoryProvider::Unavailable

    # When the server writes a mental model's page again (Brain 2's Fase 8): only when asked, from the facts added since
    # the last page, and at most once a day, so a refresh asked twice spends the owner's key once.
    MENTAL_MODEL_TRIGGER = { mode: "delta", refresh_after_consolidation: false, min_refresh_interval_seconds: 24 * 3600 }.freeze

    # The record of the model calls (P5-09) is read a page at a time, and a page never walks a whole month of millions
    # of calls: past the cap the log says it is not complete, and the meter says its total is partial.
    USAGE_PAGE = 500
    USAGE_PAGES_MAX = 40

    # The kind of a recorded call, told apart by its scope alone, as the server does: `embedding_document` and
    # `embedding_query` are embeddings, `rerank` is the reranker, `decision_*` a decision model, anything else the LLM.
    # Each kind runs in one slot of the setup, whose model on this machine is priced local.
    SLOT_OF = { "llm" => "llm", "embedding" => "embeddings", "rerank" => "reranker", "decision" => "decider" }.freeze

    # The server did not answer at all: still the contract's Unavailable, told apart only so a check can say it in words.
    class Unreachable < Unavailable; end

    # The test document of the runtime's verify sequence (spec/05 §1): stored, recalled by its word, and deleted.
    PROBE_ID = "BRAIN-VERIFY"
    PROBE_WORD = "verificacao-do-brain"

    # The label each bank's results carry (spec/05 §4); the Core's router labels each result again from the record its
    # code names, when it has one.
    LABELS = { "memory" => "[observado]", "knowledge" => "[doc]" }.freeze

    # The name of the scratch bank an update's restore is recorded against (the job, P5-10g).
    ANCHOR_NAME = "Brain: âncora do restauro"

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

      # The facts the bank holds (P5-10b, spec/05 §7): the server's own count, its nodes by fact type. The knowledge
      # bank stores verbatim, so it holds none and answers zero.
      def facts(bank)
        new.facts(bank)
      end

      # The server's own API version (P5-10b, spec/05 §7), for the Servidor card.
      def version
        new.version
      end

      # The memory bank with the settings of this mode, at the server the Core names (P5-13).
      def settle_bank(mode, server: Brain::Extensions.memory_server_url, consolidate: true)
        new(client: Client.new(base_url: server)).settle_bank(mode, consolidate:)
      end

      # The server's update (P5-10e, spec/05 §1): the archive of a bank and the way back from it, through the memory contract.
      def transfer_export(bank) = new.transfer_export(bank)

      def transfer_operation(recorded_on, operation_id) = new.transfer_operation(recorded_on, operation_id)

      def transfer_download(path, into:, limit: nil) = new.transfer_download(path, into:, limit:)

      def delete_bank(bank) = new.delete_bank(bank)

      def create_anchor(id) = new.create_anchor(id)

      def transfer_restore(recorded_on, archive, target_bank:) = new.transfer_restore(recorded_on, archive, target_bank:)

      def bank_documents(bank) = new.bank_documents(bank)

      def knowledge_listing(bank) = new.knowledge_listing(bank)

      # What answers at an address the owner is trying, or at the one in force (Examination, P5-14).
      def examine_server(server, bank:, keyed:, ours:, trial:)
        Examination.new(Client.new(base_url: server), banks: BANKS_NAMED.(bank).values, keyed:, ours:, trial:).result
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

      # The server's record of its model calls for the period, priced (usage, P5-09).
      def usage(period:, setup:)
        new.usage(period:, setup:)
      end

      # The measured price of a model, or nil when the catalog holds none (P5-09): what the Core's rebuild preview
      # estimates with. Never fetched, never typed.
      def price(model)
        Prices.for(model)
      end
    end

    # The server is where the Core says: the one its runtime started (P5-01), or another the owner chose (P5-14), where the banks have a
    # name of their own. The name goes by the client's own address, so one server is never asked for the other's bank.
    def initialize(client: Client.new(base_url: Brain::Extensions.memory_server_url))
      @client = client
      @banks = BANKS_NAMED.(Brain::Extensions.memory_bank_at(client.base_url))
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
        pending = reachable { @client.stats(@banks.fetch(bank)) }["pending_operations"].to_i.positive?
        queued.to_h { |id, document| [ id, held?(id, document) ? "done" : (pending ? "pending" : "failed") ] }
      end
    end

    # A document the bank no longer holds is already forgotten.
    def forget(id, bank:)
      reachable { bank == "knowledge" ? @client.forget_knowledge(@banks.fetch(bank), id) : @client.forget(@banks.fetch(bank), id) }
      true
    rescue Client::Failed => error
      missing?(error) ? true : raise
    end

    # The facts the bank holds (P5-10b, spec/05 §7): the server's nodes by fact type, summed. A bank the server does
    # not hold yet answers zero.
    def facts(bank)
      stats = reachable { @client.stats(@banks.fetch(bank)) }
      stats.fetch("nodes_by_fact_type", {}).sum { |_kind, count| count.to_i }
    rescue Client::Failed => error
      missing?(error) ? 0 : raise
    end

    # The memory bank, made where it is missing, with the settings the mode asks for (BankSettings). A server that refuses them, or
    # answers yes and keeps its own, is Unavailable in words: nothing is stored under settings that are not the mode's. Without
    # `consolidate`, the LLM is not set to go over what the bank has already.
    def settle_bank(mode, consolidate: true)
      bank, settings = @banks.fetch("memory"), BankSettings.for(mode, consolidate:)
      prepare_memory_bank(bank)
      return true if settings.held_by?(settings_of(bank))

      reachable { @client.configure_bank(bank, **settings.updates) }
      settings.held_by?(settings_of(bank)) || raise(Unavailable, I18n.t("hindsight.settings.ignored"))
    rescue Client::Failed => error
      raise Unavailable, I18n.t("hindsight.settings.refused", status: error.status)
    end

    # The server's own API version (P5-10b, spec/05 §7).
    def version = Client.version_in(reachable { @client.version })

    # The memory bank's answer, written by the server's LLM. Brain 2 read `text`, or `answer` on older servers. A bank
    # that does not exist yet has nothing to answer from.
    def reflect(question)
      answer = reachable { @client.reflect(@banks.fetch("memory"), question) }

      Reflection.new(text: answer["text"].presence || answer["answer"])
    rescue Client::Failed => error
      missing?(error) ? Reflection.new(text: "") : raise
    end

    def mental_models
      held = reachable { @client.mental_models(@banks.fetch("memory")) }
      Array(held["items"]).map { mental_model_of(it) }
    rescue Client::Failed => error
      missing?(error) ? [] : raise
    end

    def mental_model(id)
      reachable { @client.mental_model(@banks.fetch("memory"), id) }&.then { mental_model_of(it) }
    end

    # A model the bank already holds (409) is kept as it is: another sync may have created it a moment before. The bank
    # is created first when missing, as a store creates it.
    def keep_mental_model(spec)
      bank = @banks.fetch("memory")
      prepare_memory_bank(bank)
      reachable do
        @client.create_mental_model(bank, id: spec.id, name: spec.name, source_query: spec.source_query, tags: spec.tags, trigger: MENTAL_MODEL_TRIGGER)
      end
      true
    rescue Client::Failed => error
      error.status == 409 ? false : raise
    end

    def forget_mental_model(id)
      reachable { @client.delete_mental_model(@banks.fetch("memory"), id) }
      true
    rescue Client::Failed => error
      missing?(error) ? true : raise
    end

    def refresh_mental_model(id)
      reachable { @client.refresh_mental_model(@banks.fetch("memory"), id) }
      true
    end

    # What the server recorded for the period (P5-09), both banks: every model call it made, folded into Usage lines by
    # kind of call, operation and model, each priced by the measured catalog or local when the setup runs that slot's
    # model on this machine. The memory bank's answer says how many days the server keeps; a bank that does not exist
    # yet recorded nothing. The cost is never read from the answer: the Core computes it from the tokens and the Price.
    def usage(period:, setup:)
      logs = @banks.values.map { |bank| traces_of(bank, period) }

      UsageLog.new(rows: fold(logs.flat_map(&:first), setup), retention_days: logs.map(&:second).compact.min, complete: logs.all?(&:last))
    end

    # Raises Unavailable with the cause when the check fails (MemoryProvider::CHECKS): the server is healthy, the memory
    # bank is there (created when missing), the test document is stored at once, recalled by its word, and deleted.
    def check(name)
      case name.to_s
      when "health" then healthy? || raise(Unavailable, I18n.t("hindsight.checks.unhealthy"))
      when "bank" then prepare_memory_bank(@banks.fetch("memory"))
      when "store" then reachable { @client.retain(@banks.fetch("memory"), [ probe ], async: false) }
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

    # --- the server's update (P5-10e, spec/05 §1): the archive and the way back from it

    # Queues the export of the whole bank and answers the operation's id.
    def transfer_export(bank)
      transferred { @client.transfer_export(server_bank(bank)) }.fetch("operation_id")
    end

    # The operation as the server holds it: `status`, `error_message`, and the `result_metadata` of a completed export.
    def transfer_operation(recorded_on, operation_id)
      transferred { @client.operation(server_bank(recorded_on), operation_id) }
    end

    # Streams the archive into `into` and answers the response's headers (Net::HTTP's own Hash: name → values); `limit:`
    # nil is unbounded. On any exception the bytes written so far stay in `into`, which the caller discards.
    def transfer_download(path, into:, limit: nil)
      transferred { @client.download(path, into:, limit:) }.to_hash
    end

    # Deletes the whole bank. One the server does not hold is already deleted.
    def delete_bank(bank)
      @client.delete_bank(server_bank(bank))
      true
    rescue Client::Failed => error
      missing?(error) ? true : refused_transfer(error)
    end

    # The scratch bank a restore's operation is recorded against (the server's rule: the bank in the path must exist,
    # the target must not). Created or updated: a run a restart interrupted finds its own by the name.
    def create_anchor(id)
      transferred { @client.upsert_bank(id, name: ANCHOR_NAME, retain_extraction_mode: "chunks", enable_observations: false) }
      true
    end

    # Posts the archive as a restore into a bank that does not exist yet, recorded against `recorded_on`; answers the
    # operation's id. A target that exists is the server's 400 (the server's own words are the cause).
    def transfer_restore(recorded_on, archive, target_bank:)
      transferred { @client.transfer_import(server_bank(recorded_on), archive, target_bank_id: @banks.fetch(target_bank.to_s)) }.fetch("operation_id")
    end

    # Every document id the memory bank holds, a page of a thousand at a time; a bank the server does not hold, none.
    def bank_documents(bank)
      listed(items: "items") { |offset| @client.documents(@banks.fetch(bank), offset:) }.map { it["id"] }
    end

    # The knowledge bank's rows as the server lists them, a page of five hundred at a time; no bank, no rows.
    def knowledge_listing(bank)
      listed(items: "documents") { |offset| @client.knowledge_documents(@banks.fetch(bank), offset:) }
    end

    private
      # A bank key as the server names the bank, or a server bank id as it is (an anchor, which is no bank of the Core's).
      def server_bank(bank)
        @banks.fetch(bank.to_s, bank.to_s)
      end

      # A transfer call's answer, or Unavailable: the server did not answer (`reachable`) or refused it, the status in
      # words, so the Core's update words the cause and takes the way back.
      def transferred
        reachable { yield }
      rescue Client::Failed => error
        refused_transfer(error)
      end

      def refused_transfer(error)
        raise Unavailable, I18n.t("hindsight.transfer.failed", status: error.status)
      end

      # Every row of a paged listing, a page at a time: the server echoes the `limit` it trimmed, which says where the
      # next page starts, until the listing's `total` is covered. A bank the server does not hold holds nothing.
      def listed(items:)
        offset, rows = 0, []
        loop do
          page = reachable { yield offset }
          rows.concat(Array(page[items]))
          offset += page.fetch("limit").to_i
          break if Array(page[items]).empty? || offset >= page.fetch("total").to_i
        end
        rows
      rescue Client::Failed => error
        missing?(error) ? [] : refused_transfer(error)
      end
      # The bank's recorded calls in the period: the items, how many days the server keeps of them (from the first
      # page's answer) and whether every page was read. The server filters by the dates; a call the answer holds outside
      # the period is dropped all the same, and one whose start cannot be read is kept, as the server placed it.
      def traces_of(bank, period)
        items, kept, complete = [], nil, true

        USAGE_PAGES_MAX.times do |page|
          answer = reachable { @client.llm_requests(bank, start_date: period.begin, end_date: period.end, offset: page * USAGE_PAGE) }
          page_items = Array(answer["items"])
          kept = answer["retention_days"] if page.zero?
          items.concat(page_items)
          complete = answer["total"].nil? ? page_items.size < USAGE_PAGE : items.size >= answer["total"].to_i
          break if complete || page_items.empty?
        end

        [ items.select { in_period?(it, period) }, kept&.to_i, complete ]
      rescue Client::Failed => error
        raise unless missing?(error)

        [ [], nil, true ]
      end

      def in_period?(trace, period)
        started = time_of(trace["started_at"])
        started.nil? || period.cover?(started)
      end

      # One line per kind of call, operation, model and price, sorted by that key: the LLM's operations first, as the
      # meter lists them.
      def fold(traces, setup)
        traces.map { usage_of(it, setup) }.group_by(&:key).values.map { it.reduce(:merge) }.sort_by(&:key)
      end

      def usage_of(trace, setup)
        kind = kind_of(trace["scope"].to_s)
        model = trace["model"].to_s

        Usage.new(kind:, operation: trace["operation"], model:, requests: 1, input_tokens: trace["input_tokens"],
          output_tokens: trace["output_tokens"], price: price_for(kind, model, setup))
      end

      def kind_of(scope)
        if scope.start_with?("embedding_")
          "embedding"
        elsif scope == "rerank"
          "rerank"
        elsif scope.start_with?("decision_")
          "decision"
        else
          "llm"
        end
      end

      # A model the setup runs on this machine costs nothing; any other takes the catalog's price, or none.
      def price_for(kind, model, setup)
        if (slot = setup.slots[SLOT_OF.fetch(kind)]) && slot.local && slot.model == model
          Price.local
        else
          Prices.for(model)
        end
      end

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
          bank == "knowledge" ? @client.search_knowledge(@banks.fetch(bank), question) : @client.recall(@banks.fetch(bank), question)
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
        bank = @banks.fetch("memory")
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

      # The bank's own settings, from its template (recorded, bank_export_transfer.yml): one the bank does not set is nil.
      def settings_of(bank) = reachable { @client.export_template(bank) }["bank"].to_h

      def ingest(documents)
        bank = @banks.fetch("knowledge")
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
        held = reachable { @client.document(@banks.fetch("memory"), id) }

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
