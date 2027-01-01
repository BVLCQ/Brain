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
    # - `facts(bank)` (P5-10b) answers an Integer: the facts the bank holds (the server's own count, its nodes by
    #   fact type), for the Bancos card. A server that does not answer raises Unavailable;
    # - `version` (P5-10b) answers a String, the server's own API version, for the Servidor card. A server that does
    #   not answer raises Unavailable;
    # - the server's update (P5-10e, spec/05 §1), the archive of a bank and the way back from it, one call at a time
    #   (the job that drives them is P5-10g):
    #   - `transfer_export(bank)` queues the export of the whole bank and answers the operation's id;
    #   - `transfer_operation(recorded_on, operation_id)` answers the operation as the server holds it: a Hash whose
    #     `status` is one of pending, processing, completed, failed, cancelled or not_found, with `error_message` when
    #     it failed and, for a completed export, the `result_metadata` naming the archive (`download_url`, a relative
    #     path of the same server; `byte_size`; `filename`). `recorded_on` is a bank key, or a server bank id as it is;
    #   - `transfer_download(path, into:, limit: nil)` streams the archive at `path` into the IO as it arrives, never
    #     held whole, and answers the response's headers as a Hash (Content-Type, Content-Disposition, and
    #     Content-Length when the server knew the size); `limit:` nil is unbounded, and past a limit the read stops. On
    #     any exception the bytes written so far stay in the IO, which the caller discards: it keeps the IO only on a
    #     returned answer;
    #   - `delete_bank(bank)` deletes a whole bank on the server; one it does not hold counts as deleted;
    #   - `create_anchor(id)` creates the scratch bank a restore's operation is recorded against: the server needs a bank
    #     that exists, and the restored one must not;
    #   - `transfer_restore(recorded_on, archive, target_bank:)` posts the archive at the path as a multipart file, as a
    #     restore into a bank that does not exist yet, and answers the operation's id;
    #   - `bank_documents(bank)` answers every document id the memory bank holds, a page at a time, and
    #     `knowledge_listing(bank)` the knowledge bank's rows as the server lists them (each with `document_id`); a bank
    #     the server does not hold answers nothing. A server that refuses or does not answer raises Unavailable;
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
    # - `examine_server(server, bank:, keyed:, ours:, trial:)`, when memory may be in a server that is not Brain's (P5-14, spec/05 §1b),
    #   says what answers at that address, as a ServerExamination, sending no text of the owner's: whether it is a server this provider
    #   speaks to, whether it takes the key (`keyed`: he gave one) or asks for none, and whether the banks Brain would keep there, `bank`
    #   and what the provider derives from it, have somebody's documents (`ours`: they are Brain's already). With `trial` the address is
    #   one he is only trying: every call goes as `memory.server_test`, with `server` as its `secret` where the key is to go, and the key
    #   goes only once the server asked for one or showed what it is. Without it the calls are `memory.server`'s, to the server in force;
    # - `settle_bank(mode, server:, consolidate: true)` (P5-13, spec/05 §2), from a provider with more than one way to read a document,
    #   gives the memory bank the settings of that way, made or changed: `embed`, each kept as the text it is, no LLM called; `full`, the
    #   owner's LLM draws facts from it and consolidates them. With `consolidate: false` the LLM is not yet set to go over what the bank
    #   already has. It answers true only when the bank has them, read back from the server, and raises Unavailable in PT-BR words when
    #   the server refuses them, keeps its own or does not answer. The Core asks it before each batch it stores, and says `full` only
    #   once the owner said yes to the cost. A provider without it has no modes: it keeps documents one way, whatever the mode is, and
    #   the Core asks for no rebuild and says nothing of how they were read. If that way calls an LLM, its own page has to say so;
    # - `usage(period:, setup:)` (P5-09, H-01) answers a UsageLog: every model call the provider's server recorded for
    #   the period (a Range of Times, end exclusive), folded into Usage lines by kind of call, operation and model, with
    #   the tokens it counted and the Price its catalog holds for the model (Price.local when the Setup runs that
    #   slot's model on this machine, nil when no price is known). The Core computes the cost; a server's own figure
    #   is never read. A server that does not answer raises Unavailable. A provider that holds prices may also answer
    #   `price(model)`, the Price of one model or nil, which the Core's rebuild preview estimates with (spec/05 §2).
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
    # error fails only the documents at hand, which wait longer after each try. Everywhere else any other error, and an answer that is
    # not what is said here, counts as a server that does not answer (Memory::Provider::Broken).
    #
    # The Core calls each through Memory::Provider, which says which are questions, answered with every write to Brain's database refused, and
    # which are acts. A call added here is named there.
    module MemoryProvider
      CAPABILITY = "memory.recall"
      DECIDE_CAPABILITY = "memory.decide"
      REFLECT_CAPABILITY = "memory.reflect"

      class Unavailable < StandardError; end

      # The provider legs, in the order the router runs them: what was observed, then the knowledge documents.
      BANKS = %w[ memory knowledge ].freeze

      # The runtime's verify sequence (spec/05 §1), in order.
      CHECKS = %w[ health bank store recall forget ].freeze

      # What a server at an address of the owner's came to (`examine_server`): good to use; no answer; not a server of this provider's; of
      # a version it does not speak; asking for a key he gave none; refusing the one he gave; with somebody's documents in the bank; with no
      # safe connection to it; with no place for the documents of reference.
      SERVER_STATES = %w[ ready unanswered stranger version key_missing key_refused occupied insecure no_knowledge ].freeze

      # `version` is the server's own word, or nil; `open` says that it answers with no key.
      ServerExamination = Data.define(:state, :version, :open) do
        def initialize(state:, version: nil, open: false)
          raise ArgumentError, "unknown server state: #{state.inspect}" unless SERVER_STATES.include?(state.to_s)

          super(state: -state.to_s, version: version&.then { -it.to_s.first(40) }, open: open == true)
        end
      end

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

      # The decider's answer: `yes` or `no`, its reason when it gave one, which provider and model answered, and
      # the tokens the wire gave (P5-09b), nil when it gave none — so the hosted line gets priced and a wire
      # whose shape Brain does not know stays "custo não estimado". Only a non-negative integer is a count: a
      # negative, a fraction or a word is a wire vouching for nothing, never a guessed `to_i` away from zero
      # (a "12" read as 12, a free call). The tokens live in Brain's own usage record (Memory::Usage), never in
      # the immutable events.
      Verdict = Data.define(:answer, :reason, :provider, :model, :input_tokens, :output_tokens) do
        def initialize(answer:, reason:, provider:, model:, input_tokens: nil, output_tokens: nil)
          raise ArgumentError, "a verdict is yes or no, not #{answer.inspect}" unless ANSWERS.include?(answer.to_s)

          super(answer: -answer.to_s, reason: reason.presence&.then { -it.to_s }, provider: -provider.to_s, model: model&.then { -it.to_s },
            input_tokens: tokens(input_tokens), output_tokens: tokens(output_tokens))
        end

        def yes?
          answer == "yes"
        end

        private

          def tokens(value)
            value if value.is_a?(Integer) && value >= 0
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

      # What a provider charges for a model (P5-09, H-01): US dollars per million input and output tokens, or per
      # request where the provider bills by the call, as its own page said it on `measured_on`, which `source` names.
      # The catalog of a provider that implements the contract holds these; the Core computes every cost from them and
      # from recorded usage, never from a number a server or an LLM gives. A model with no Price is not estimated.
      # `Price.local` is a model that runs on this machine: there is nothing to pay, whatever it recorded.
      Price = Data.define(:input, :output, :request, :source, :measured_on) do
        def initialize(input: nil, output: nil, request: nil, source: nil, measured_on: nil)
          super(input: rate(input), output: rate(output), request: rate(request), source: source.presence&.to_s, measured_on:)
        end

        def self.local
          new(input: 0, output: 0, request: 0)
        end

        def local?
          source.nil?
        end

        # The cost of a usage: tokens by their million, requests by their unit.
        def cost(input_tokens, output_tokens, requests)
          (BigDecimal(input_tokens.to_s) * (input || 0) + BigDecimal(output_tokens.to_s) * (output || 0)) / 1_000_000 +
            BigDecimal(requests.to_s) * (request || 0)
        end

        private
          def rate(value)
            value.nil? ? nil : BigDecimal(value.to_s)
          end
      end

      # One line of recorded usage (P5-09): the kind of call (`llm`, `embedding`, `rerank`, `decision`, `decider`), the
      # operation it served as the server names it (`retain`, `reflect`…, nil when it served none), the model, the calls
      # and the tokens counted, and the Price it is computed at, or nil when none is known. `recorded` says what was
      # counted: `tokens` (the server counted what each call read and wrote) or `calls` (only how many calls were made,
      # so a price per token cannot be applied and the cost is not estimated; a local one still costs nothing).
      Usage = Data.define(:kind, :operation, :model, :requests, :input_tokens, :output_tokens, :price, :recorded) do
        RECORDED = %w[ tokens calls ].freeze

        def initialize(kind:, operation:, model:, requests:, input_tokens:, output_tokens:, price:, recorded: "tokens")
          raise ArgumentError, "recorded is one of #{RECORDED.join(', ')}" unless RECORDED.include?(recorded.to_s)

          super(kind: -kind.to_s, operation: operation.presence&.to_s, model: -model.to_s, requests: requests.to_i,
            input_tokens: input_tokens.to_i, output_tokens: output_tokens.to_i, price:, recorded: -recorded.to_s)
        end

        # The cost in US dollars, computed from the tokens and the Price; nil when there is no Price, or when only the
        # calls were recorded and the model is not local.
        def cost
          if price && (recorded == "tokens" || price.local?)
            price.cost(input_tokens, output_tokens, requests)
          end
        end

        # What makes two lines the same line: the call, the model, what was recorded and the price snapshot that
        # prices it — the snapshot whole (its source, its rates and the day it was measured), so the same leaf at
        # two snapshots reads as two lines, each priced at its own, never the first's. The strings keep the key
        # nil-free, so it stays comparable throughout; Comparable, so a month's lines sort by it.
        def key
          [ kind, operation.to_s, model, recorded, price&.source.to_s, price&.local? == true,
            price&.input.to_s, price&.output.to_s, price&.request.to_s, price&.measured_on.to_s ]
        end

        def merge(other)
          with(requests: requests + other.requests, input_tokens: input_tokens + other.input_tokens, output_tokens: output_tokens + other.output_tokens)
        end
      end

      # The usage a provider recorded for a period: its lines, how many days the provider keeps of that record
      # (`retention_days`, nil when it keeps everything), and whether `complete` holds every call the provider
      # still has of the period (false when the reading stopped at a cap, so the Core says the total is partial).
      # What the provider deleted of the period before the reading is not in `complete`: the answer counts nothing
      # of it, so the Core asks `trimmed?` and `whole?` with its own clock.
      UsageLog = Data.define(:rows, :retention_days, :complete) do
        def initialize(rows:, retention_days: nil, complete: true)
          super(rows: rows.map(&:itself), retention_days: retention_days&.to_i, complete: complete == true)
        end

        # Whether the provider's retention trimmed the period before it was read: one that begins before
        # `retention_days` back from `now` reaches into what the provider deletes (Hindsight sweeps its record
        # hourly and deletes every call older than its retention: docs/reports/hindsight.md §3), and the answer
        # counts the survivors alone, reading as complete with fewer rows. The reading reaches such a period only
        # partially.
        def trimmed?(period, now:)
          !retention_days.nil? && period.begin < now - retention_days.days
        end

        # Whether the log is a whole reading of the period: every page was read, and nothing of the period was
        # trimmed away. The fold keeps what a partial reading holds and proves nothing by it.
        def whole?(period, now:)
          complete && !trimmed?(period, now:)
        end
      end
    end
  end
end
