module Brain
  module Extensions
    # The memory contract an extension implements (spec/05 §4, spec/11 §3). Its engine registers one provider, a class of
    # its own that answers `recall(question, bank:, limit:)` with Recollections from that bank; the extension's manifest
    # provides CAPABILITY. The Core's Memory::Router asks the one provider that is on, a leg per bank, and never compares
    # scores across banks.
    module MemoryProvider
      CAPABILITY = "memory.recall"

      # The provider legs, in the order the router runs them: what was observed, then the knowledge documents.
      BANKS = %w[ memory knowledge ].freeze

      # One result: its bank, the code it cites (`TASK-0901`, `DOC-0003`), its label (`[doc]`, `[observado]`), the text
      # that answers, and its score within its bank.
      Recollection = Data.define(:bank, :code, :label, :excerpt, :score)
    end
  end
end
