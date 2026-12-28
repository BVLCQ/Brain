# Feeds the memory banks from the database, one way (spec/05 §2): Brain sends what is pending and has the provider
# forget what was removed. Pending work is decided by each document's signature, so an unchanged document is never sent
# again. A store the provider queued is tracked until it is done; a failed store or forget waits longer after each try
# (Memory::Document::BACKOFF). A server that does not answer ends the run, and the job tries again later.
#
# It runs debounced after writes (Memorable) and inside Auto-sync, and writes no domain record: its rows are
# bookkeeping. Rebuild clears the banks and sends everything again, once the owner has seen what it sends.
class Memory::Sync
  # Documents per store.
  BATCH_SIZE = 25

  # Writes within this window share one run.
  DEBOUNCE = 30.seconds
  DEBOUNCE_KEY = "memory/sync/request"
  # When a run last left the server holding what Brain has, and nothing else.
  IN_STEP_KEY = "memory/sync/in_step"

  Unavailable = Brain::Extensions::MemoryProvider::Unavailable

  # What one run did: the documents sent, confirmed and forgotten; what is still pending (never sent, changed, queued,
  # waiting for a retry, or removed and not forgotten yet); the originals whose stored file was skipped; and whether documents were
  # held, for a server that would send them to a provider he does not choose now (Memory.withheld?), or for a memory started over and not
  # settled yet (Memory::Renewal), whose account is not to be written on.
  Report = Data.define(:sent, :confirmed, :forgotten, :pending, :skipped, :held)

  # What a rebuild sends, shown before the owner confirms it: documents and characters per bank, the tokens the memory
  # bank's extraction reads, and their cost in full mode at the given price (per million tokens). With no price, the
  # cost is not estimated; outside full mode there is no LLM to pay.
  Preview = Data.define(:mode, :documents, :characters, :tokens, :price, :digest) do
    def cost
      if mode == "full" && price
        (BigDecimal(tokens) * BigDecimal(price.to_s) / 1_000_000).round(2)
      end
    end

    def cost_label
      if mode != "full"
        I18n.t("memory.rebuild.no_cost")
      elsif cost
        I18n.t("memory.rebuild.cost", cost: ActiveSupport::NumberHelper.number_to_rounded(cost, precision: 2, separator: ","))
      else
        I18n.t("memory.rebuild.cost_unknown")
      end
    end
  end

  class << self
    # Debounced: every write asks again, and only the last request in the window runs. Nothing is asked while memory is
    # off.
    def request_later(wait: DEBOUNCE)
      if Memory.provider
        token = SecureRandom.uuid
        store.write(DEBOUNCE_KEY, token, expires_in: wait + 1.hour)
        Memory::SyncJob.set(wait:).perform_later(token)
      end
    end

    # The job's way in: a request that a later one replaced does nothing. What is left pending asks again, when the
    # first wait ends.
    def run_requested(token)
      if [ nil, token ].include?(store.read(DEBOUNCE_KEY))
        new.run.tap { |report| request_later(wait: next_wait) if report.pending.positive? }
      end
    end

    def in_step!(now = Time.current) = store.write(IN_STEP_KEY, now)
    def in_step_since?(moment) = !!store.read(IN_STEP_KEY)&.after?(moment)

    attr_writer :store

    # Where the debounce keeps the last request.
    def store
      @store || Rails.cache
    end

    private
      def next_wait
        retry_at = Memory::Document.where(retry_at: Time.current..).minimum(:retry_at)
        retry_at ? [ retry_at - Time.current, DEBOUNCE ].max : Memory::Document::BACKOFF.first
      end
  end

  def initialize(corpus: Memory::Corpus.new, provider: Memory.provider)
    @corpus = corpus
    @provider = provider&.attributes&.fetch(:provider)&.constantize
    @sent = @confirmed = @forgotten = 0
    @held = false
  end

  def run
    if @provider
      forget_anothers_models if Memory::Document.of_another.exists?
      @rows = Memory::Document.keyed
      settle_queued
      forget_removed
      send_pending
    end

    report.tap { self.class.in_step! if @provider && it.pending.zero? }
  rescue Unavailable => error
    Rails.error.report(error, handled: true, context: { memory_sync: true })
    report
  end

  # What a rebuild would send now. With no price given, the LLM's measured one is used (the provider's catalog, P5-09),
  # so the owner confirms a rebuild against what the model costs; a model with no price leaves the cost unestimated.
  def preview(price: nil)
    documents = corpus.documents.group_by(&:bank)
    price ||= @provider.respond_to?(:price) ? @provider.price(MemorySetup.current.model_of("llm"))&.input : nil

    Preview.new(mode: Memory.mode, documents: documents.transform_values(&:size),
      characters: documents.transform_values { |bank| bank.sum { it.content.size } },
      tokens: documents.fetch("memory", []).sum { tokens_of(it.content) }, price:, digest: corpus.digest)
  end

  # Clears the banks and sends everything again (H-02). Only the owner rebuilds, and only what his preview showed: a
  # corpus that changed since then is refused, so the cost he confirmed is the cost he pays.
  def rebuild(digest:)
    refuse_rebuild

    if digest == corpus.digest
      forget_anothers_models if Memory::Document.of_another.exists? || Memory::Document.untold?
      take_stock if Memory::Document.untold?
      Memory::Document.find_each { forget(it) }
      run
    else
      raise Brain::Error::Validation.new(I18n.t("memory.rebuild.stale"), field: "digest")
    end
  end

  # Sends every knowledge document again, as the restore of a failed update does (Memory::Update, P5-10g): the
  # server's copy is a cache of Brain's own verbatim texts, and a store replaces the document under the same id, so
  # the rows stay as they are and nothing is forgotten first.
  def restore_knowledge
    return if held?

    @rows = Memory::Document.keyed
    corpus.documents.select { it.bank == "knowledge" }.each_slice(BATCH_SIZE) { send_batch("knowledge", it) }
  end

  private
    attr_reader :corpus

    def refuse_rebuild
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "memory_rebuilt")
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("memory.rebuild.owner_required")
      elsif @provider.nil?
        raise Brain::Error::Validation.new(I18n.t("memory.rebuild.memory_off"), field: "mode")
      elsif Memory.withheld?
        raise Brain::Error::Validation.new(I18n.t("memory.withheld"), field: "mode")
      elsif unfinished?
        raise Brain::Error::Validation.new(I18n.t("memory.unfinished"), field: "mode")
      end
    end

    # The pages the server's LLM wrote of another Brain's records, and the questions they were written from: a code is another record
    # here. They go first, while nothing is asked of the server yet (Memory.of_another?).
    def forget_anothers_models
      if @provider.respond_to?(:mental_models)
        Array(@provider.mental_models).map(&:id).grep(Memory::MentalModels::ID).each { @provider.forget_mental_model(it) }
      end
    end

    # With nobody to say what the server has, it says so itself, and all of it goes.
    def take_stock
      held = { "memory" => @provider.bank_documents("memory"), "knowledge" => @provider.knowledge_listing("knowledge").pluck("document_id") }
      Memory::Document.take_over(held.flat_map { |bank, ids| ids.uniq.map { { "bank" => bank, "document_id" => it, "signature" => "?" } } }, another: true)
    end

    # Each queued store the provider has finished is confirmed; a failed one is sent again after its wait. The provider
    # checks each against the document the store sent, while the corpus still has it: an older copy in the bank is not
    # that store done.
    def settle_queued
      documents = corpus.documents.index_by { [ it.bank, it.id ] }

      @rows.values.select { it.state == "queued" }.group_by(&:bank).each do |bank, rows|
        states = @provider.status(rows.to_h { [ it.document_id, sent_with(documents[[ bank, it.document_id ]], it) ] }, bank:)

        rows.each do |row|
          case states[row.document_id]
          when "done" then row.confirm.then { @confirmed += 1 }
          when "failed" then row.retry_later(I18n.t("memory.sync.operation_failed", operation: row.operation_id))
          end
        end
      end
    end

    # The document as the row's store sent it, or nil once it was removed or changed since.
    def sent_with(document, row)
      document if document&.signature == row.signature
    end

    # A removed document is forgotten once its queued store, if any, has settled, and not before a failed forget's wait.
    def forget_removed
      wanted = corpus.documents.to_set { [ it.bank, it.id ] }
      removed = @rows.values.reject { wanted.include?([ it.bank, it.document_id ]) || it.state == "queued" || (it.state == "stored" && it.waiting?) }

      removed.each { forget(it) }
    rescue Unavailable => error
      # A server that does not answer makes them all wait, as it does a batch of stores (send_batch).
      removed.reject(&:destroyed?).each { it.retry_forget_later(error.message) }
      raise
    end

    def forget(row)
      @provider.forget(row.document_id, bank: row.bank)
      row.destroy!
      @rows&.delete([ row.bank, row.document_id ])
      @forgotten += 1
    rescue Unavailable
      raise
    rescue StandardError => error
      row.retry_forget_later(error.message)
    end

    # The memory bank first, then the knowledge bank, as the router reads them. He may refuse a provider while a sync is at work, so it
    # is asked before each batch.
    def send_pending
      documents = pending.group_by(&:bank)

      Brain::Extensions::MemoryProvider::BANKS.each do |bank|
        documents.fetch(bank, []).each_slice(BATCH_SIZE) do |batch|
          return if (@held = held?)

          send_batch(bank, batch)
        end
      end
    end

    def held? = Memory.withheld? || unfinished?

    def unfinished? = Memory::Runtime.new.unfinished?

    def pending
      corpus.documents.select { |document| (row = @rows[[ document.bank, document.id ]]).nil? || row.sendable?(document.signature) }
    end

    def send_batch(bank, documents)
      operations = @provider.store(documents, bank:)

      documents.each do |document|
        if (operation_id = operations[document.id])
          row_for(bank, document).queue(document.signature, operation_id)
        else
          row_for(bank, document).confirm(document.signature)
        end
      end

      @sent += documents.size
    rescue Unavailable => error
      documents.each { row_for(bank, it).retry_later(error.message, signature: it.signature) }
      raise
    rescue StandardError => error
      documents.each { row_for(bank, it).retry_later(error.message, signature: it.signature) }
    end

    def row_for(bank, document)
      @rows[[ bank, document.id ]] ||= Memory::Document.new(bank:, document_id: document.id)
    end

    def report
      Report.new(sent: @sent, confirmed: @confirmed, forgotten: @forgotten, pending: pending_count, skipped: corpus.skipped, held: @held)
    end

    def pending_count
      if @provider
        rows, wanted = Memory::Document.keyed, corpus.documents.index_by { [ it.bank, it.id ] }
        wanted.count { |key, document| rows[key]&.then { it.state == "stored" && it.signature == document.signature && !it.of_another? } != true } + (rows.keys - wanted.keys).size
      else
        0
      end
    end

    # Roughly four characters a token, as providers count Portuguese and English prose.
    def tokens_of(text)
      (text.size / 4.0).ceil
    end
end
