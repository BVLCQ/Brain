# The memory provider as the Core calls it (spec/11 §5.4). Each call of the contract (Brain::Extensions::MemoryProvider) is a question, which
# the extension answers with every write refused, or an act, which changes its server. Both are in the extension's own voice, whoever
# wanted the memory. A question's answer that is worked out as it is walked (an Enumerator) is walked inside it. A call to the server goes out
# from inside, so nothing here opens a transaction, and the deadline is the caller's.
class Memory::Provider
  QUESTIONS = %i[ recall status facts version bank_documents knowledge_listing transfer_operation transfer_download environment decide usage price
    reflect mental_models mental_model ].freeze
  ACTS = %i[ store forget settle_bank transfer_export transfer_restore create_anchor delete_bank keep_mental_model forget_mental_model refresh_mental_model ].freeze
  # `check` is either, by what it checks: a page asks whether the server is up, and the rest of the sequence makes a bank and keeps a document.
  CHECKED_BY_ASKING = %w[ health recall ].freeze

  # Of the registry's entry (Memory.provider), or nil with none on.
  def self.of(entry) = entry && new(entry.extension, entry.attributes.fetch(:provider).constantize)

  # Whether the extension that gives the memory is here and cannot be asked anything: its class does not load, or fails at the first
  # question. The extension may be anybody's, and the screen that leads out of it must open all the same.
  def self.broken?(entry)
    of(entry).respond_to?(:recall)
    false
  rescue StandardError, ScriptError => error
    Rails.error.report(error, handled: true)
    true
  end

  def initialize(extension, contract)
    @extension, @contract = extension, contract
  end

  def to_s = @contract.name

  private
    def method_missing(name, *args, **options, &)
      return super unless respond_to_missing?(name)

      if question?(name, args)
        Brain::Extensions.asking(@extension) { @contract.public_send(name, *args, **options, &).then { it.is_a?(Enumerator) ? it.to_a : it } }
      else
        Brain::Extensions.acting_as(@extension) { @contract.public_send(name, *args, **options, &) }
      end
    end

    def respond_to_missing?(name, _all = false) = name.in?([ *QUESTIONS, *ACTS, :check ]) && @contract.respond_to?(name)

    def question?(name, args) = name == :check ? args.first.in?(CHECKED_BY_ASKING) : name.in?(QUESTIONS)
end
