# Memory extensions that do not work, each as a real one would not (P10-01a): the class is there and says it has every call, and what is
# missing or wrong is met when it is called. `Soro::Sumiu` is a class that is not there.
module BrokenProviders
  CALLS = [ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS, :check ].freeze

  module ::Soro
    CALLS = BrokenProviders::CALLS

    # Lacks a library, asked for where it is used.
    class Emperrado
      CALLS.each { |name| define_singleton_method(name) { |*, **| require "soro/que_nao_veio" } }
    end

    # Calls a method that nothing has.
    class Errado
      CALLS.each { |name| define_singleton_method(name) { |*, **| nil.fatiar } }
    end

    # Lets its client's error by, which the contract does not.
    class Fechado
      CALLS.each { |name| define_singleton_method(name) { |*, **| raise Errno::ECONNREFUSED } }
    end

    # Asks for what Brain refuses.
    class Recusado
      CALLS.each { |name| define_singleton_method(name) { |*, **| raise Brain::Extensions::Refused.new(:command_unknown, field: "command", command: "forno.ligar") } }
    end

    # Answers something that is not what was asked, and says the server is up.
    class Torto
      WRONG = { facts: "três", version: "1\xFF", price: "barato", usage: [ 1 ], recall: 7, status: nil, store: nil, mental_models: "um", mental_model: "um", reflect: "sim",
        decide: "talvez", bank_documents: nil, knowledge_listing: [ 1 ], transfer_operation: "pronto" }.freeze
      CALLS.each { |name| define_singleton_method(name) { |*, **| WRONG[name] } }
    end

    # Has a recall, and does without the rest of the contract.
    class Mudo
      def self.recall(*, **) = []
    end
  end

  LOADED = %w[ Soro::Emperrado Soro::Errado Soro::Fechado Soro::Recusado Soro::Torto Soro::Mudo ].freeze

  # The memory given by that extension, in that mode, while the block runs.
  def with_provider(name, mode: "full")
    official = Switching.instance_method(:use_memory_of).bind_call(self, name)
    MemorySetup.current.update!(mode:)
    yield
  ensure
    Brain::Extensions.registry = official
  end
end
