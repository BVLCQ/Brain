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
    # - `forget(id, bank:)` removes the document and what was drawn from it; a document the bank lacks is forgotten;
    # - `environment(setup)`, when its server runs in a container, answers the variables that container reads for the
    #   Setup: a Hash of name → String, or → Secret where a slot's key goes. The provider never reads a key (spec/11 R8):
    #   the Core's Memory::EnvFile puts each in, and writes only the `HINDSIGHT_API_*` variables (ADR-0004 §4);
    # - `decide(question)`, from a provider whose manifest also provides DECIDE_CAPABILITY (P5-08, G-08), asks the
    #   decider the owner chose (the Question's Slot) and answers a Verdict. It reaches the decider only through
    #   `Brain::Extensions.request` as `memory.decider`, naming the `decider` slot as its `secret`: the Core puts the key
    #   in (R8). A decider that does not answer, or answers no yes or no, raises Unavailable;
    # - `check(name, server:)`, when its server runs on this machine (P5-01), runs one check of the runtime's verify
    #   sequence against the server at `server` (the loopback address the Core's runtime picked), in CHECKS' order: the
    #   server answers, the memory bank exists (created when missing), a test document is stored synchronously, recalled
    #   and deleted. It raises Unavailable with a PT-BR cause the owner reads on the live job's card.
    #
    # A provider whose manifest also provides REFLECT_CAPABILITY (P5-07) answers, in full mode only, what its server's
    # LLM draws from the memory bank. The Core decides when (the mode, the owner's switch, who asks) and what (the
    # catalog); the provider only carries it to its server:
    #
    # - `reflect(question)` answers a Reflection: the server's synthesized answer to the question, from the memory bank;
    # - `mental_models` answers every MentalModel the memory bank holds, and `mental_model(id)` one, or nil;
    # - `keep_mental_model(spec)` creates the MentalModelSpec's model, and answers true, or false when the bank already
    #   holds one with its id;
    # - `forget_mental_model(id)` deletes it, a model the bank lacks counting as forgotten;
    # - `refresh_mental_model(id)` asks the server to write the model's page again, which spends the owner's LLM key.
    #
    # A provider whose server does not answer raises Unavailable, and Memory::Sync stops and tries again later; any other
    # error fails only the documents at hand, which wait longer after each try.
    module MemoryProvider
      CAPABILITY = "memory.recall"
      DECIDE_CAPABILITY = "memory.decide"
      REFLECT_CAPABILITY = "memory.reflect"

      class Unavailable < StandardError; end

      # The provider legs, in the order the router runs them: what was observed, then the knowledge documents.
      BANKS = %w[ memory knowledge ].freeze

      # The runtime's verify sequence (spec/05 §1), in order.
      CHECKS = %w[ health bank store recall forget ].freeze

      # Where a queued store stands.
      STATES = %w[ done pending failed ].freeze

      # What the decider is asked, and what it answers.
      QUESTIONS = %w[ same_task ].freeze
      ANSWERS = %w[ yes no ].freeze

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

      # How memory runs, as the Core hands it to `environment`: the mode (`none`, `embed`, `full`), the Slots that run in
      # it by name (`llm`, `embeddings`, `reranker`), and the LLM's model per operation. It holds no key.
      Setup = Data.define(:mode, :slots, :models) do
        def initialize(mode:, slots:, models:)
          super(mode: -mode.to_s, slots: slots.to_h.transform_keys { -it.to_s }.freeze, models: models.to_h.transform_keys { -it.to_s }.transform_values { -it.to_s }.freeze)
        end
      end

      # One slot: its provider from the Core's catalog (`anthropic`, `local`, `custom`…), its endpoint (nil when the
      # vendor's own SDK knows it), its model, and whether it runs on this machine.
      Slot = Data.define(:provider, :base_url, :model, :local) do
        def initialize(provider:, base_url:, model:, local:)
          super(provider: -provider.to_s, base_url: base_url&.then { -it.to_s }, model: model&.then { -it.to_s }, local: local == true)
        end
      end

      # One task as the decider sees it (P5-08): its code, its title and its people's slugs, and nothing else of it.
      Subject = Data.define(:code, :title, :people) do
        def initialize(code:, title:, people:)
          super(code: -code.to_s, title: -title.to_s, people: people.map { -it.to_s }.freeze)
        end
      end

      # What the Core asks the decider: the kind of question (`same_task`: is one of these tasks a duplicate of the
      # other?), the Subjects it is about, and the decider's Slot, which holds no key.
      Question = Data.define(:kind, :subjects, :slot) do
        def initialize(kind:, subjects:, slot:)
          raise ArgumentError, "unknown decider question: #{kind.inspect}" unless QUESTIONS.include?(kind.to_s)

          super(kind: -kind.to_s, subjects: subjects.to_a.freeze, slot:)
        end
      end

      # The decider's answer: `yes` or `no`, its reason when it gave one, and which provider and model answered.
      Verdict = Data.define(:answer, :reason, :provider, :model) do
        def initialize(answer:, reason:, provider:, model:)
          raise ArgumentError, "a verdict is yes or no, not #{answer.inspect}" unless ANSWERS.include?(answer.to_s)

          super(answer: -answer.to_s, reason: reason.presence&.then { -it.to_s }, provider: -provider.to_s, model: model&.then { -it.to_s })
        end

        def yes?
          answer == "yes"
        end
      end

      # What the server's LLM answered a question from the memory bank (`reflect`): its text, which is not yet a fact.
      Reflection = Data.define(:text) do
        def initialize(text:)
          super(text: -text.to_s)
        end
      end

      # A mental model the Core asks the provider to keep: its id (`mm-proj-91`), its name, the question its page answers,
      # with the record's state the Core computed written in, and the tags that bound what it reads (`proj:PROJ-91`).
      MentalModelSpec = Data.define(:id, :name, :source_query, :tags) do
        def initialize(id:, name:, source_query:, tags:)
          super(id: -id.to_s, name: -name.to_s, source_query: -source_query.to_s, tags: tags.map { -it.to_s }.freeze)
        end
      end

      # A mental model as the bank holds it: its page (nil until it is first written), when that page was last written,
      # and whether the last attempt to write it again failed.
      MentalModel = Data.define(:id, :name, :content, :refreshed_at, :refresh_failed) do
        def initialize(id:, name:, content:, refreshed_at:, refresh_failed:)
          super(id: -id.to_s, name: -name.to_s, content: content.presence&.then { -it.to_s }, refreshed_at:, refresh_failed: refresh_failed == true)
        end
      end

      # Where a slot's key goes in `environment`'s answer.
      Secret = Data.define(:slot) do
        def initialize(slot:)
          super(slot: -slot.to_s)
        end
      end
    end
  end
end
