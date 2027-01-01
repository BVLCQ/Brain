# The memory provider as the Core calls it (spec/11 §5.4). Each call of the contract (Brain::Extensions::MemoryProvider) is a question, which
# the extension answers with every write refused, or an act, which changes its server. Both are in the extension's own voice, whoever
# wanted the memory. A question's answer that is worked out as it is walked (an Enumerator) is walked inside it. A call to the server goes out
# from inside, so nothing here opens a transaction, and the deadline is the caller's.
#
# The extension may be anybody's, and no page of Brain fails for it: whatever it raises that the contract does not say, and an answer that is not one,
# is reported here and raised as Broken, which every caller handles as the contract's Unavailable.
class Memory::Provider
  QUESTIONS = %i[ recall status facts version bank_documents knowledge_listing transfer_operation transfer_download examine_server environment decide usage price
    reflect mental_models mental_model ].freeze
  ACTS = %i[ store forget settle_bank transfer_export transfer_restore create_anchor delete_bank keep_mental_model forget_mental_model refresh_mental_model ].freeze
  # `check` is either, by what it checks: a page asks whether the server is up, and the rest of the sequence makes a bank and keeps a document.
  CHECKED_BY_ASKING = %w[ health recall ].freeze

  # The contract lets these fail in words of their own, which Memory::Sync keeps on the documents at hand and goes on to the others.
  OWN_FAILURES = %i[ store forget ].freeze

  # What a page, a list or a job reads from each answer, which decides whether it is one. What is not here, its caller looks at.
  ANSWERS = {
    facts: ->(answer) { answer.is_a?(Integer) },
    version: ->(answer) { answer.nil? || answer.is_a?(String) },
    price: ->(answer) { price?(answer) },
    usage: ->(answer) { answer.is_a?(Brain::Extensions::MemoryProvider::UsageLog) && answer.rows.all? { it.is_a?(Brain::Extensions::MemoryProvider::Usage) && price?(it.price) } },
    mental_models: ->(answer) { Array(answer).all? { model?(it) } },
    mental_model: ->(answer) { model?(answer) },
    bank_documents: ->(answer) { answer.is_a?(Array) && answer.all?(String) },
    knowledge_listing: ->(answer) { answer.is_a?(Array) && answer.all? { it.is_a?(Hash) && it["document_id"].is_a?(String) } },
    examine_server: ->(answer) { answer.is_a?(Brain::Extensions::MemoryProvider::ServerExamination) },
    status: ->(answer) { answer.is_a?(Hash) },
    store: ->(answer) { answer.is_a?(Hash) },
    transfer_operation: ->(answer) { answer.is_a?(Hash) }
  }.freeze

  # The extension failed, not its server: it lacks a library or a method, or answered something else. Whoever asks takes it as a server that
  # does not answer, and the error itself is in the log.
  class Broken < Brain::Extensions::MemoryProvider::Unavailable; end

  class << self
    # Of the registry's entry (Memory.provider), or nil with none on. The extension may be anybody's, and its class may not load: then it
    # seems to have every call, so that none is taken for one it does without, and each is Broken.
    def of(entry) = entry && new(entry.extension, contract_of(entry), name: entry.attributes.fetch(:provider))

    # Whether the extension that gives the memory is here and its class does not load: nothing can be asked of it.
    # What every page asks (its foot) does not `report` it: a page about the memory does.
    def broken?(entry, report: true) = entry.present? && contract_of(entry, report:).nil?

    private
      def contract_of(entry, report: true)
        entry.attributes.fetch(:provider).constantize
      rescue StandardError, ScriptError => error
        Rails.error.report(error, handled: true, context: { extension: entry.extension }) if report
        nil
      end

      def price?(value) = value.nil? || value.is_a?(Brain::Extensions::MemoryProvider::Price)

      def model?(value) = !value.is_a?(Brain::Extensions::MemoryProvider::MentalModel) || value.refreshed_at.nil? || value.refreshed_at.acts_like?(:time)
  end

  def initialize(extension, contract, name: contract.name)
    @extension, @contract, @name = extension, contract, name
  end

  def to_s = @name

  private
    # What the contract says a provider raises goes on to who asked, and so does a full disk's. A refusal of Brain's own (an address the extension
    # did not declare, a write in a question) goes on as Unavailable in its own words; Memory::Decider alone needs it as it is, to tell a
    # call that never left from one that did.
    def method_missing(name, ...) = call?(name) ? call(name, ...) : super

    def call(name, *args, **options, &)
      answered(name) { question?(name, args) ? ask(name, *args, **options, &) : act(name, *args, **options, &) }
    rescue Brain::Extensions::MemoryProvider::Unavailable, Brain::DiskRefusal, Outbound::TooLarge
      raise
    rescue StandardError, ScriptError => error
      raise if error.is_a?(StandardError) && name.in?(OWN_FAILURES) || error.is_a?(Brain::Error) && name == :decide

      Rails.error.report(error, handled: true, context: { extension: @extension, call: name })
      raise error.is_a?(Brain::Error) ? Brain::Extensions::MemoryProvider::Unavailable.new(error.message) : broken
    end

    def ask(name, ...) = Brain::Extensions.asking(@extension) { contract.public_send(name, ...).then { it.is_a?(Enumerator) ? it.to_a : it } }

    def act(name, ...) = Brain::Extensions.acting_as(@extension) { contract.public_send(name, ...) }

    def answered(name)
      yield.tap do |answer|
        raise TypeError, "#{self} answered a #{answer.class} to #{name}" unless legible?(answer) && ANSWERS.fetch(name) { ->(_) { true } }.(answer)
      end
    end

    # No page can be drawn with a text that is not UTF-8.
    def legible?(value)
      case value
      when String then value.ascii_only? || value.encoding == Encoding::UTF_8 && value.valid_encoding?
      when Array then value.all? { legible?(it) }
      when Hash then value.all? { |key, held| legible?(key) && legible?(held) }
      when Data then legible?(value.to_h.values)
      else true
      end
    end

    def contract = @contract || raise(broken)

    def broken = Broken.new(I18n.t("memory.provider.broken", extension: @extension))

    def respond_to_missing?(name, _all = false) = call?(name) && (@contract.nil? || @contract.respond_to?(name))

    def call?(name) = name.in?([ *QUESTIONS, *ACTS, :check ])

    def question?(name, args) = name == :check ? args.first.in?(CHECKED_BY_ASKING) : name.in?(QUESTIONS)
end
