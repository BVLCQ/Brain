module Brain
  module Extensions
    # The memory contract an extension implements (spec/05 §2 and §4, spec/11 §3). Its engine registers one provider, a
    # class of its own; the extension's manifest provides CAPABILITY. The Core's Memory::Router asks the one provider
    # that is on, a leg per bank, and never compares scores across banks. The Core's Memory::Sync feeds it, one way:
    #
    # - `recall(question, bank:, limit:)` answers Recollections from that bank;
    # - `store(documents, bank:)` keeps each Document in that bank, replacing the one with its id, and answers a Hash
    #   of document id → the operation id of queued work, or nil for a document already stored;
    # - `status(queued, bank:)` answers a Hash of document id → one of STATES, for documents whose store was queued;
    #   `queued` maps each id to the Document that store sent, and a bank holding another version of it is not done. A
    #   nil Document (one removed or changed since) is done once the bank holds any version;
    # - `forget(id, bank:)` removes the document and what was drawn from it; a document the bank lacks is forgotten.
    #
    # A provider whose server does not answer raises Unavailable, and Memory::Sync stops and tries again later; any other
    # error fails only the documents at hand, which wait longer after each try.
    module MemoryProvider
      CAPABILITY = "memory.recall"

      class Unavailable < StandardError; end

      # The provider legs, in the order the router runs them: what was observed, then the knowledge documents.
      BANKS = %w[ memory knowledge ].freeze

      # Where a queued store stands.
      STATES = %w[ done pending failed ].freeze

      # One result: its bank, the code it cites (`TASK-0901`, `DOC-0003`), its label (`[doc]`, `[observado]`), the text
      # that answers, and its score within its bank.
      Recollection = Data.define(:bank, :code, :label, :excerpt, :score)

      # One document Brain keeps in a bank. Its id is its record's code (`SRC-0042`, `DEC-0146`) and its tags are Brain
      # 2's vocabulary (`pessoa:<slug>`, `proj:<PROJ-#>`…), sorted. The signature covers everything a store sends, so a
      # document whose signature the bank already holds is never sent again.
      Document = Data.define(:id, :bank, :title, :content, :tags) do
        def initialize(id:, bank:, title:, content:, tags: [])
          super(id: -id.to_s, bank: -bank.to_s, title: -title.to_s, content: -content.to_s, tags: tags.map { -it.to_s }.uniq.sort.freeze)
        end

        def signature
          Digest::SHA256.hexdigest(JSON.generate([ id, bank, title, content, tags ]))
        end
      end
    end
  end
end
