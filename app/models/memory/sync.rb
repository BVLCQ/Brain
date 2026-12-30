# Feeds the memory banks from the database, one way (spec/05 §2): Brain sends what is pending and has the provider
# forget what was removed. Pending work is decided by each document's signature, so an unchanged document is never sent
# again. A store the provider queued is tracked until it is done; a failed store or forget waits longer after each try
# (Memory::Document::BACKOFF). A server that does not answer ends the run, and the job tries again later.
#
# It runs debounced after writes (Memorable) and inside Auto-sync, and writes no domain record: its rows are
# bookkeeping. Rebuild clears the banks and sends everything again, once the owner has seen what it sends.
#
# How the memory bank reads a document, whole or by the LLM, is Memory::Reading's (P5-13): each batch goes after the bank has those
# settings, and a rebuild is what changes a bank from one to the other. One sync or rebuild works at a time.
class Memory::Sync
  # Documents per store.
  BATCH_SIZE = 25

  # Writes within this window share one run.
  DEBOUNCE = 30.seconds
  DEBOUNCE_KEY = "memory/sync/request"
  # When a run last left the server holding what Brain has, and nothing else.
  IN_STEP_KEY = "memory/sync/in_step"
  # The lock a sync or a rebuild holds while it works (Memory::Runtime::Lock).
  LOCK = "brain-sync"

  Unavailable = Brain::Extensions::MemoryProvider::Unavailable

  # What one run did: the documents sent, confirmed and forgotten; what is still pending (never sent, changed, queued,
  # waiting for a retry, or removed and not forgotten yet); the originals whose stored file was skipped; and whether documents were
  # held, for a server that would send them to a provider he does not choose now (Memory.withheld?), or for a memory started over and not
  # settled yet (Memory::Renewal), whose account is not to be written on.
  Report = Data.define(:sent, :confirmed, :forgotten, :pending, :skipped, :held)

  # What a rebuild sends, shown before the owner confirms it: documents and characters per bank, the tokens the memory
  # bank's extraction reads, and in full mode what the LLM costs to read them (Memory::ReadingCost). With no price, the
  # cost is not estimated; outside full mode there is no LLM to pay. `strangers` are the documents the memory bank has and Brain's
  # record does not name: a rebuild clears them too. The digest is of all that he says yes to.
  Preview = Data.define(:mode, :documents, :characters, :tokens, :cost, :strangers, :digest) do
    def cost_label
      if mode != "full" then I18n.t("memory.rebuild.no_cost")
      elsif cost.nil? then I18n.t("memory.rebuild.cost_unknown")
      elsif cost.zero? && documents["memory"].to_i.positive? then I18n.t("memory.rebuild.cost_here")
      elsif cost.positive? && cost < 0.01 then I18n.t("memory.rebuild.cost_least")
      else I18n.t("memory.rebuild.cost", cost: ActiveSupport::NumberHelper.number_to_rounded(cost, precision: 2, separator: ",", delimiter: "."))
      end
    end

    # What the cost counts, and what it leaves out; nil where there is none.
    def cost_covers = (I18n.t("memory.rebuild.cost_covers") if mode == "full" && !cost&.zero?)
  end

  # How long a rebuild waits for a sync at work.
  TURN_WAIT = 60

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
    @provider = Memory::Provider.of(provider)
    @sent = @confirmed = @forgotten = 0
    @held = false
  end

  # With another sync or a rebuild at work, it sends nothing, and what is pending is asked for again.
  def run
    taking_turns { catch_up } if @provider
    report.tap { self.class.in_step! if @provider && it.pending.zero? }
  rescue Memory::Runtime::Lock::Busy
    report
  rescue Unavailable => error
    Rails.error.report(error, handled: true, context: { memory_sync: true })
    report
  end

  # What a rebuild would send now, and its cost. `strangers` are asked of the server first (`strangers`), by who may wait for it.
  def preview(strangers: [])
    documents = corpus.documents.group_by(&:bank)
    contents = documents.fetch("memory", []).map(&:content)
    cost = Memory::ReadingCost.new(provider: @provider).of(contents) if Memory.mode == "full"

    Preview.new(mode: Memory.mode, documents: documents.transform_values(&:size),
      characters: documents.transform_values { |bank| bank.sum { it.content.size } },
      tokens: contents.sum { Memory::ReadingCost.tokens_of(it) }, cost:, strangers: strangers.size, digest: digest(cost, strangers))
  end

  # The documents the memory bank has that Brain's record does not name, by id. None of a server that does not answer: the job asks it
  # again, and what it then finds is not what he said yes to.
  def strangers
    @provider.respond_to?(:bank_documents) ? strangers_there : []
  rescue Unavailable
    []
  end

  # Clears the banks and sends everything again (H-02), the memory bank with the settings of the mode. Only the owner rebuilds, and only
  # what his preview showed: a corpus, a mode, an LLM, a price or a bank that changed since then is refused, so the cost he confirmed is
  # the cost he pays. The same job tried again goes on from where it was cut: what the LLM read under that yes is not read, nor paid, twice.
  def rebuild(digest:, run: nil)
    refuse_rebuild

    taking_turns(wait: TURN_WAIT) do
      next or_say_it_was_cut { catch_up } if agreed_in?(run)

      strangers = or_say_nothing_was_done { @provider.respond_to?(:bank_documents) ? strangers_there : [] }
      if digest != preview(strangers:).digest || Memory::Agreement.spent?(run)
        raise Brain::Error::Validation.new(I18n.t("memory.rebuild.stale"), field: "digest")
      end

      start_over(strangers, run:)
    end
    report.tap { it.pending.zero? ? self.class.in_step! : self.class.request_later }
  rescue Memory::Runtime::Lock::Busy
    raise Brain::Error::Validation.new(I18n.t("memory.rebuild.busy"), field: "digest")
  end

  # Everything again into a memory started over (Memory::Renewal), by the LLM only when it is the one its plan showed (`agreed`, its
  # Memory::Agreement.terms); otherwise each text whole, and the page asks for his yes. Asked twice, what went is not sent, nor paid, again.
  def refill(agreed: nil, run: nil)
    taking_turns(wait: TURN_WAIT) do
      if reading.wanted != reading.current && agreed_to?(agreed, run) then start_over([], run:)
      else catch_up
      end
    end
    report
  rescue Unavailable => error
    Rails.error.report(error, handled: true, context: { memory_sync: true })
    report
  end

  # Sends every knowledge document again, as the restore of a failed update does (Memory::Update, P5-10g): the
  # server's copy is a cache of Brain's own verbatim texts, and a store replaces the document under the same id, so
  # the rows stay as they are and nothing is forgotten first.
  def restore_knowledge
    return if held?

    @rows = Memory::Document.keyed
    corpus.documents.select { it.bank == "knowledge" }.each_slice(BATCH_SIZE) { send_batch("knowledge", it) }
  end

  # How many documents of each bank the server is not known to have as they are now: those to send, and those it is still storing.
  def missing
    return {} unless @provider

    rows = Memory::Document.keyed
    corpus.documents.reject { |document| rows[[ document.bank, document.id ]]&.then { it.state == "stored" && it.text_signature == document.signature && !it.of_another? } }
      .group_by(&:bank).transform_values(&:size)
  end

  # What this did, and what is still missing, by Brain's own record: before it ran, all that is missing.
  def report
    Report.new(sent: @sent, confirmed: @confirmed, forgotten: @forgotten, pending: pending_count, skipped: corpus.skipped, held: @held)
  end

  private
    attr_reader :corpus

    def catch_up(reading = self.reading.current, anothers: false)
      @reading = reading
      forget_anothers_models if Memory::Document.of_another.exists?
      @rows = Memory::Document.keyed
      clear_marked(anothers:)
      settle_queued
      forget_removed
      send_pending
      consolidate
    end

    # The settings first, so a server that refuses them has lost nothing. Then, in one write, his yes and a mark on every document the
    # server has: what is to go goes before anything is stored, whoever takes it up. So a rebuild cut from here on is finished by the next
    # sync, by the same yes, and one cut before it changed nothing.
    def start_over(strangers, run:)
      wanted = reading.wanted
      or_say_nothing_was_done { reading.settle(wanted, consolidate: false) }

      or_say_it_was_cut do
        forget_anothers_models if Memory::Document.of_another.exists? || Memory::Document.untold?
        take_stock if Memory::Document.untold?
        mark_to_clear(wanted, strangers, run)
        catch_up(wanted, anothers: true)
      end
    end

    def or_say_it_was_cut
      yield
    rescue Unavailable => error
      self.class.request_later
      raise Brain::Error::Validation.new(I18n.t("memory.rebuild.cut", why: error.message), field: "digest")
    end

    def agreed_to?(terms, run) = terms.present? && terms == Memory::Agreement.terms && !Memory::Agreement.spent?(run)

    def agreed_in?(run) = reading.current == Memory::Reading::BY_LLM && Memory::Agreement.current.given_in?(run)

    def or_say_nothing_was_done
      yield
    rescue Unavailable => error
      raise Brain::Error::Validation.new(I18n.t("memory.rebuild.not_begun", why: error.message), field: "digest")
    end

    def reading = Memory::Reading.new(provider: @provider)

    def strangers_there
      (@provider.bank_documents("memory") - Memory::Document.told.where(bank: "memory").pluck(:document_id)).sort
    end

    # The corpus alone in embed, which costs no LLM; in full mode, which LLM reads and the cost too.
    def digest(cost, strangers)
      parts = [ Memory.mode == "full" ? [ "full", Memory::Agreement.terms, cost&.to_s ] : nil, strangers.presence ].compact
      parts.any? ? Digest::SHA256.hexdigest(JSON.generate([ corpus.digest, *parts ])) : corpus.digest
    end

    def taking_turns(wait: 0, &)
      machine = Memory::Runtime.new.machine
      (wait / Memory::Runtime::POLL).times do
        return Memory::Runtime::Lock.new(machine.data_dir, LOCK).hold(&)
      rescue Memory::Runtime::Lock::Busy
        machine.pause(Memory::Runtime::POLL)
      end
      Memory::Runtime::Lock.new(machine.data_dir, LOCK).hold(&)
    end

    # Another Brain's documents stay marked as its own until each is forgotten, so that nothing is asked of them (Memory.of_another?).
    def mark_to_clear(reading, strangers, run)
      Memory::Document.transaction do
        reading == Memory::Reading::BY_LLM ? Memory::Agreement.give(run:) : Memory::Agreement.withdraw
        unsent = { operation_id: nil, attempts: 0, retry_at: nil, last_error: nil, stored_at: nil }

        Memory::Document.told.where.not(id: Memory::Document.of_another).group_by(&:bank).each do |bank, rows|
          signature = bank == "memory" ? Memory::Reading.sign(Memory::Document::TO_CLEAR, reading) : Memory::Document::TO_CLEAR
          Memory::Document.where(id: rows).update_all(signature:, state: "failed", **unsent)
        end
        (strangers - Memory::Document.where(bank: "memory").pluck(:document_id)).each do
          Memory::Document.create!(bank: "memory", document_id: it, signature: Memory::Reading.sign(Memory::Document::TO_CLEAR, reading), state: "failed")
        end
      end
    end

    # One the server fails to forget stays marked, and waits as any other forget does; the rest go on.
    def clear_marked(anothers:)
      @rows.values.select { (it.to_clear? || (anothers && it.of_another?)) && !it.waiting? }.each { forget(it) }
    end

    # The LLM goes over what the bank has once nothing is there that is to leave it, with a batch to send or none.
    def consolidate
      return if @reading != Memory::Reading::BY_LLM || read_otherwise?("memory") || held? || another_llm?("memory")

      agreement = Memory::Agreement.current
      reading.settle(@reading) unless agreement.nil? || agreement.consolidating? || Memory::Document.to_go.any?
    end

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
      elsif reading.wanted == Memory::Reading::BY_LLM && !Credential.exists?(key: MemorySetup.credential_key("llm"))
        raise Brain::Error::Validation.new(I18n.t("memory.rebuild.no_key"), field: "mode")
      elsif reading.wanted == Memory::Reading::BY_LLM && Memory::ServerSetup.new.another_llm?
        raise Brain::Error::Validation.new(I18n.t("memory.rebuild.another_llm"), field: "mode")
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
      document if document&.signature == row.text_signature
    end

    # A removed document is forgotten once its queued store, if any, has settled, and not before a failed forget's wait.
    def forget_removed
      wanted = corpus.documents.to_set { [ it.bank, it.id ] }
      removed = @rows.values.reject { wanted.include?([ it.bank, it.document_id ]) || it.state == "queued" || ((it.state == "stored" || it.to_clear?) && it.waiting?) }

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

    # The memory bank first, then the knowledge bank, as the router reads them. He may refuse a provider, or change the mode, while a sync
    # is at work, so both are asked before each batch.
    def send_pending
      documents = pending.group_by(&:bank)

      Brain::Extensions::MemoryProvider::BANKS.each do |bank|
        documents.fetch(bank, []).each_slice(BATCH_SIZE) do |batch|
          return if (@held = held? || another_llm?(bank)) || read_otherwise?(bank)

          send_batch(bank, batch)
        end
      end
    end

    def read_otherwise?(bank) = bank == "memory" && reading.current != @reading

    def held? = Memory.withheld? || unfinished?

    # What he said yes to is one LLM, and the server may still have another: a change of model whose apply failed.
    def another_llm?(bank) = bank == "memory" && @reading == Memory::Reading::BY_LLM && Memory::ServerSetup.new.another_llm?

    def unfinished? = Memory::Runtime.new.unfinished?

    def pending
      corpus.documents.select { |document| (row = @rows[[ document.bank, document.id ]]).nil? || row.sendable?(document.signature) }
    end

    def send_batch(bank, documents)
      if bank == "memory"
        reading.settle(@reading)
        Memory::Agreement.withdraw if @reading == Memory::Reading::WHOLE
      end
      operations = @provider.store(documents, bank:)

      documents.each do |document|
        if (operation_id = operations[document.id])
          row_for(bank, document).queue(signed(document), operation_id)
        else
          row_for(bank, document).confirm(signed(document))
        end
      end

      @sent += documents.size
    rescue Unavailable => error
      documents.each { row_for(bank, it).retry_later(error.message, signature: signed(it)) }
      raise
    rescue StandardError => error
      documents.each { row_for(bank, it).retry_later(error.message, signature: signed(it)) }
    end

    def signed(document) = document.bank == "memory" ? Memory::Reading.sign(document.signature, @reading) : document.signature

    def row_for(bank, document)
      @rows[[ bank, document.id ]] ||= Memory::Document.new(bank:, document_id: document.id)
    end

    def pending_count
      if @provider
        missing.values.sum + (Memory::Document.keyed.keys - corpus.documents.map { [ it.bank, it.id ] }).size
      else
        0
      end
    end
end
