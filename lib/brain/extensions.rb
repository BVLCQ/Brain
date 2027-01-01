module Brain
  # The public extension API (N-02, spec/11 §3). An official extension names nothing of the Core but this module, and
  # test/static/extensions_public_api_test.rb holds it to that:
  # - its engine's `register_points(ext)` receives a Points, through which it registers into the registry;
  # - its record types inherit Record, which brings codes, events and provenance;
  # - its subscribers receive an Event, a frozen copy of what happened;
  # - its memory provider answers the MemoryProvider contract with Recollections;
  # - its import entry receives ImportRecords, frozen Brain 2 records;
  # - its calls to a host go through `request`, for the Outbound purposes its manifest declares;
  # - it reads areas, people and the plan through Areas, People and Planning, and grows the plan only behind the Core's
  #   gate; the owner's tasks, his shifts and what was last read of a source, through Tasks, Shifts and Sources;
  # - `git_repos` reads and fetches the followed repositories through Repositories, and keeps what it read with
  #   `snapshot`; a door lists its own sources through Sources;
  # - the Core runs its routines through `routine`;
  # - a broken rule raises Refused.
  module Extensions
    # Official extensions ship in this repository, one Rails engine per folder (spec/11 §1). config/application.rb
    # requires their engines before boot, so Rails sets them up like any engine.
    OFFICIAL = "extensions"

    # The Brain release a manifest's `requires_brain` is judged against (spec/11 §4).
    BRAIN_VERSION = Constants::VERSION

    # The actor kind of every write an import entry makes (spec/09).
    IMPORT_ACTOR_KIND = "import"

    # The actor kind of every write an extension makes for itself (P1-17, spec/11 §5.4), named with its own name.
    EXTENSION_ACTOR_KIND = "extension"

    # The most bytes one snapshot keeps, as `inbox.snapshot_save` takes (Documents::SnapshotsController::CONTENT_LIMIT).
    SNAPSHOT_LIMIT = 5_000_000

    # A call made once its `deadline` passed: nothing was sent. It is a Timeout::Error, as a call that runs out of time on
    # the way is, so a caller handles both alike.
    class DeadlinePassed < Timeout::Error; end

    class << self
      # The points every loaded extension registered. The Core reads it: Codes for prefixes, Event for subscribers.
      attr_accessor :registry

      # Read again on every boot and code reload, so the registry always matches the manifests on disk.
      def load_official
        self.registry = Registry.new.tap { Loader.new(it).load(Rails.root.join(OFFICIAL)) }
      end

      # Whether an extension is on (spec/11 §5.2): what only enhances it shows its extra part then, and only then. One
      # whose package did not load is not, whatever its switch says (Extension.on).
      def on?(name)
        ::Extension.on.exists?(name: name.to_s)
      end

      # What the extensions that are on registered at a point of the interface (P2-12): their nav items, pages, record
      # tabs, Início blocks, ⌘K actions, Revisão kinds, settings panels, health checks and wizard steps, in the order the
      # extensions were turned on, then in the order each registered them. A turned-off extension's are left out, so its
      # pages, blocks and items leave the screens and come back with it (spec/04 §4, O-06). Nothing is asked of the
      # database while no loaded extension registers the point.
      def slots(point)
        entries = registry.entries(point)
        return [] if entries.empty?

        order = ::Extension.turned_on
        entries.select { order.include?(it.extension) }.sort_by.with_index { |entry, index| [ order.index(entry.extension), index ] }
      end

      # Another extension's record by any form of its code, as that extension's contract shows it (spec/11 §5.1, §5.4): a
      # frozen hash of the fields its manifest exports for the record type. Nil when no record has the code, when the code
      # is the Core's, or while the extension that owns it is off (O-05).
      def find_record(code) = find_records([ code ]).values.first

      # Many of them at once, each under its code in the current form, in one query per type: what a page that names one on every row reads.
      def find_records(codes) = owned(codes).flat_map { |entry, records| asking(entry.extension) { records.map { [ it.code, exported(entry, it) ] } } }.to_h

      # What happened to each of many records, under its code in the current form, in the order it was recorded, in one query more than `find_records`: frozen
      # Events, of the ones that extension's manifest exports (`exports.events`) and no other. What Brain 2 recorded reads as Brain's own (Record.retell).
      def histories(codes)
        owned(codes).reduce({}) do |found, (entry, records)|
          shown = registry.manifest(entry.extension).exports["events"].to_a
          events = ::Event.where(eventable: records).order(:id).group_by(&:eventable_id)
          found.merge(asking(entry.extension) { records.to_h { |record| [ record.code, events[record.id].to_a.flat_map { told(record.class, it) }.select { it.action.in?(shown) }.freeze ] } })
        end
      end

      # Every record of another extension's type, named as a manifest reads it (`processes.process`), in code order and
      # as that extension's contract shows them. Empty while the extension that owns the type is off (O-05), or when no
      # extension registers it.
      def records(name)
        extension, key = name.to_s.split(".", 2)
        entry = registry.entries(:record_type).find { it.extension == extension && it.key == key && !it.declared? }

        if entry && on?(extension)
          asking(extension) { entry.attributes[:model].constantize.order(:code).map { exported(entry, it) } }
        else
          []
        end
      end

      # Runs the block as extension `name`, with its own scoped identity (P1-17, spec/11 §5.4): every event it records
      # names `actor_kind: extension` and the extension, under the presence that drove it, which it never takes over.
      # It carries none of the owner's words (no relay, R7), and it writes only inside a command (`run`, R5). The Core
      # calls it when it hands control to an extension: an event to its subscriber, and, as they land, its routines. An
      # extension's code never calls it (test/static/extensions_public_api_test.rb refuses it there), and an extension
      # acting never takes another's identity: only the Core's hand-over (Registry#hand) passes control from one
      # extension to another, so `command_not_exported` and `record_not_owned` always judge the real caller.
      def acting_as(name, &)
        raise ArgumentError, "an extension acts under its own name, not #{name.inspect}" unless Manifest::NAME.match?(name.to_s)

        refuse_anothers_name(name)
        ::Current.set(actor_kind: EXTENSION_ACTOR_KIND, actor_name: name.to_s, quote: nil, command: nil, &)
      end

      # Asks extension `name` a question that changes nothing (spec/11 §5.4): what its class answers for a page, a list, a reading or a
      # text, whoever wanted it. It speaks for itself, with nothing of the request that wanted the answer (who is there, by what way, from
      # which phone, his words, a token's scopes, a caller's voice), and every write is refused. Only the zone stays, so its days are Brain's,
      # and that nobody is present, which lends nothing. So a page of his being drawn never does an act that is his, nor any other. The
      # Core alone asks, at each place spec/11 §5.4 lists (test/static/asked_extensions_test.rb), and what has to change something is a
      # command (`run`). It is no wall against code that means harm, which shares this process.
      def asking(name, &) = answering(name, presence: ::Current.presence == "unattended" ? "unattended" : "system", &)

      # The same for a template of the extension's, drawn inside a page: the Core's own helpers draw there too, and have to know a phone
      # from the computer (PhoneControlsHelper), so who is there and by what way stay. The voice is still the extension's own.
      def drawing(name, &) = answering(name, presence: ::Current.presence, via: ::Current.via, &)

      # Runs the block as command `name` (R5, spec/11 §5.4): the one way an extension writes. The command must be in
      # the catalog, and its extension on; an extension acting runs its own commands, and another's only when that one
      # exports it, whose gates then apply. Nothing runs when it is refused.
      def run(name, &)
        command = registry.command(name) || raise(Refused.new(:command_unknown, field: "command", command: name.to_s))

        if (actor = ::Current.acting_extension)
          refuse_unless_on(actor)
          refuse_unexported(command, actor)
        end
        refuse_unless_on(command.extension)

        ::Current.set(command: command.key, &)
      end

      # Runs the block as the extension that owns the command running now (P3-02): a served command's class acts with its
      # own identity, so every rule of §5.4 judges it, whoever called. The caller's voice, words, presence and actor are
      # kept for `speaking_for`, which lends the voice to the command's own records only, and for `command_caller`,
      # which hands them to the Core's structural gate when the command grows the plan.
      def serving(command, &)
        caller = { voice: ::Current.voice, quote: ::Current.quote, presence: ::Current.presence, actor_name: ::Current.actor_name }
        ::Current.set(caller_voice: caller) { acting_as(command.extension) { run(command.key, &) } }
      end

      # Who called the served command running now ({ voice:, quote:, presence:, actor_name: }), or nil outside one:
      # the Core's structural gate judges and records the caller (PlanChange), as the command's own gate admitted them.
      def command_caller
        ::Current.caller_voice if ::Current.command
      end

      # Runs the block (a record's `track_event`) in the voice of the caller of the served command running now, when the
      # record is of the command's own extension: its presence rules judge the owner or the agent who asked. Any other
      # record, the Core's included, is judged with the voice `extension` (R7). Outside a served command it changes nothing.
      def speaking_for(model, owner: registry.record_type_of(model.name)&.extension, &)
        command = registry.command(::Current.command) if ::Current.command
        caller = ::Current.caller_voice

        if caller && command && owner == command.extension
          ::Current.set(lent_voice: caller[:voice], quote: caller[:quote], &)
        else
          yield
        end
      end

      # Refuses a write of `model`'s rows or events by the extension acting now (R5, spec/11 §5.4): outside a command,
      # or of another extension's record type inside a command that is not that extension's. The Core's records go
      # through the Core's own methods, whose gates apply. Nothing is checked when no extension acts.
      def authorize_write(model)
        if (extension = ::Current.acting_extension)
          command = registry.command(::Current.command) if ::Current.command
          raise Refused.new(:write_outside_command, field: "command", extension:) unless command

          if (owner = registry.record_type_of(model.name)&.extension) && owner != command.extension
            raise Refused.new(:record_not_owned, field: "command", extension:, owner:, command: command.key)
          end
        end
      end

      # A duration as people type it ("90m", "1h30", "2h"), in minutes: the Core's reading (Effort), so no extension
      # reads it another way (L-06).
      def minutes(value)
        ::Effort.parse(value)
      end

      # The minutes as people type them back into a field (90 → "1h30"): the Core's writing, so an extension's form
      # shows a duration exactly as the Core's forms do (P3-11a).
      def duration(minutes)
        ::Effort.format(minutes)
      end

      # What Brain keeps of the way that extension `name` gives a phone (N-14): Brain::Extensions::PhoneWay.
      def phone_way(name) = ::Phone::Way.told(name.to_s)

      # The computer Brain runs on (N-10): `apple_silicon`, `intel_mac`, `linux` or `wsl2`. For an official extension that uses a program of
      # the owner's, whose place is another on each.
      def platform = Platform.current.kind

      # Now, on the clock of the machine's zone (B-14), so an extension's days are Brain's: `now.to_date` is today, and
      # `now.time_zone` the zone.
      def now = ::Current.time

      # A code in its current form, from any form Brain accepts, legacy ones included (`A-0146`, `G1`, `P3.2`, C-04); nil
      # when the value is no code. The Core's reading (Codes.parse), so no extension reads codes another way.
      def code(value)
        ::Codes.parse(value)
      end

      # Whether a text is one line with something written on it, by the Core's one rule (Brain::OneLine): what a title is.
      def one_line?(text) = OneLine.of?(text)

      # A line of what a gated command would write, for its `plan` (spec/11 §4, #72): `key` is the sentence in the
      # extension's locale, `values` what goes in it, each shown as a text somebody wrote unless it is a `word` or another
      # line. The Core's own Gate::Line, so the owner reads an extension's plan by the same rule as Brain's.
      def line(key, **values) = ::Gate::Line.say(key, **values)

      # A code, a slug or a status, shown bare in a `line`. What is not one word is shown as somebody's text all the same.
      def word(value) = ::Gate::Line.id(value.to_s)

      # Writes Brain 2 records through extension `name`'s import entry (spec/09): `by` is the importing extension
      # (`brain2_import`), and every event written, the switch-on included, names it as an `import` actor. The extension
      # and its chain are turned on first, as the system's own step. Nothing is written when a record's type is one the
      # entry does not accept, while nobody is present, or when there is nothing to import; the entry runs in the
      # caller's transaction, so its failure undoes the whole import. Returns the names turned on, like
      # Extension#turn_on.
      def import(name, records, by:)
        entry = registry.import_entry_of(name)
        extension = ::Extension.find_by(name: name.to_s) if entry
        raise Refused.new(:import_entry_missing, field: "name", extension: name.to_s) unless extension

        records = records.map { ImportRecord.from(it) }
        refuse_undeclared_types(entry, records)
        refuse_unattended(name)

        if records.any?
          ::Current.set(actor_kind: IMPORT_ACTOR_KIND, actor_name: by.to_s) do
            ::Extension.transaction do
              extension.turn_on(prov: "sistema").tap { entry.attributes[:to].constantize.call(records) }
            end
          end
        else
          []
        end
      end

      # Runs extension `name`'s routine `key` (spec/11 §5; P4-07: git_repos' fetch, which `brain_sources.repos_fetch`
      # runs on demand and Auto-sync's step 2 will) as that extension, inside the command the routine names (R5), under
      # the presence that asked, and answers what the routine's class answers. Refused while the extension is off, or
      # when it registers no such routine.
      def routine(name, key)
        entry = registry.entries(:routine).find { it.extension == name.to_s && it.key == key.to_s }
        raise Refused.new(:routine_unknown, field: "routine", extension: name.to_s, routine: key.to_s) unless entry

        refuse_unless_on(name)
        acting_as(name) { run(entry.attributes[:command]) { entry.attributes[:with].constantize.call } }
      end

      # Keeps what an extension read from outside as an original, before anything is drawn from it (G-02; the Core's
      # snapshot, `inbox.snapshot_save`'s): under a stable `key`, named by `prefix`, as the extension's own fact, sourced
      # to the key. Content equal to the key's last pull is silence. Answers the original's code and whether it is new.
      def snapshot(key:, content:, prefix:)
        if (extension = ::Current.acting_extension) && ::Current.command.nil?
          raise Refused.new(:write_outside_command, field: "command", extension:)
        end
        if content.to_s.bytesize > SNAPSHOT_LIMIT
          raise Refused.new(:snapshot_too_long, field: "content", extension: extension.to_s.presence || I18n.t("extensions.core"), limit: SNAPSHOT_LIMIT)
        end

        last = ::Original.where(key:).order(:id).last
        original = ::Original.snapshot(key:, content:, prefix:, prov: "doc", source: key)

        { code: original.code, new: original != last && original.previously_new_record? }.freeze
      end

      # Where the memory server answers: the loopback address the Core's runtime picked for it (P5-01, spec/05 §1), the default port until it
      # picked one; or the address of another server, once the owner said yes to it (P5-14, spec/05 §1b). The memory provider's client
      # talks to it.
      def memory_server_url
        ::MemorySetup.current.server_url || ::Memory::Runtime.server_url
      end

      # The name of Brain's memory bank in the server at this address, or nil for the provider's own: a server that is not Brain's may have
      # others' banks, so there it has a name nobody else gives.
      def memory_bank_at(server)
        setup = ::MemorySetup.current
        setup.server_bank if setup.server_at?(server)
      end

      # The one way an extension reaches a host (spec/11 §4, J-07): Outbound.request, for a purpose the extension's
      # manifest declares in `outbound`, or its own (`egress`), and only while it is on. A purpose it did not declare, an extension
      # that is not loaded, off or not installed is refused here, before Outbound is asked: nothing is sent or listed.
      # What goes through, Outbound judges and lists in the egress register like any call of the Core's, and its
      # refusal (Outbound::Refused) and network errors reach the caller unchanged. Returns Outbound's response.
      #
      # `secret` names a memory slot whose key the call carries (P5-08): the Core reads the slot's Credential and puts
      # it in the `Authorization` header on the way out, over any the extension set, so the extension never holds the
      # value (R8) and it never rides in a URL. Only on a call of the extension that gives
      # the memory (`Memory.extension`), only the slot the purpose is for (`memory.decider` takes `decider`), only over
      # `https` to a host of the provider the owner chose for that slot (never to this machine, where any listener would
      # read it), and only a key the owner gave; anything else is refused before Outbound is asked. The local decider is the one exception: Brain's own key for it, only to the exact loopback address its runtime picked. `own` is the
      # extension's own key, under its own purpose, for the one host its manifest names in `credential` (Extension::Network).
      #
      # `timeout:` is the most seconds the call waits to connect, and then for each read or write (Outbound's default
      # when nil). Inside `deadline`, the time left before it bounds each of those waits too, whichever is shorter, and a
      # call made once it has passed raises DeadlinePassed before anything is sent or listed. Each wait is bounded, not
      # the whole call: a server that drips its answer can keep one call past the deadline, by up to the time left per
      # read.
      # A command cannot call out: it runs in the transaction of its act (or, a read or a `plan`, where nothing may be
      # written), so the call's row in the register would not outlive it (#125). It is refused before anything is sent.
      #
      # `into:` (an IO) and `limit:` (bytes) are Outbound's streaming read, handed on as they are (P5-10e): a large
      # answer, a memory bank's archive, is written there as it arrives and never held whole. `limit:` defaults to
      # nothing, which is unbounded; with one, the read stops with Outbound::TooLarge once it passes it. On any
      # exception (TooLarge, Overdue, Unavailable when the host stops answering mid-stream) the bytes written so far
      # stay in the IO: a caller discards the IO on any exception, and keeps it only on a returned response, whose
      # body is unread. The option is the public API's, as every call here is: the Core's runtime and an extension's
      # client use it the same way.
      def request(extension, purpose, url, payload_class:, method: :get, body: nil, headers: {}, secret: nil, timeout: nil, into: nil, limit: nil)
        manifest = registry.manifest(extension)
        raise Refused.new(:not_loaded, field: "name", extension: extension.to_s) unless manifest
        refuse_undeclared_purpose(manifest, purpose)
        refuse_off(manifest)
        refuse_in_command(manifest)
        refuse_anothers_name(manifest.name)
        refuse_anothers_memory(manifest, purpose, url)
        if secret
          headers = headers.to_a.reject { |name, _| name.to_s.casecmp?("authorization") }
          # Asked before anything is, so a call with no key asks no name; and read again on its way out (Outbound's `bearer`).
          bearer = -> { key_for(manifest, purpose, url, secret) }.tap(&:call)
        elsif purpose.to_s == ::Outbound::Policy::SERVER && ::MemorySetup.current.server_at?(url)
          headers = headers.to_a.reject { |name, _| name.to_s.casecmp?("authorization") }
          bearer = -> { other_server_key(manifest, url) } if ::MemorySetup.server_key
        end
        refuse_anothers_provider(manifest, purpose, url)

        ::Outbound.request(purpose.to_s, url, payload_class:, method:, body:, headers:, timeout: bounded(timeout), into:, limit:, bearer:)
      end

      # How a `request` fails when the host does not answer as it should, for the caller to rescue.
      def network_errors = ::Outbound::NETWORK_ERRORS

      # How it fails when the answer passes the `limit`, for the same.
      def too_large = ::Outbound::TooLarge

      # Runs the block with a deadline `seconds` from now for every `request` made inside it (a recall leg's, spec/05
      # §4): each call's connect, read and write waits at most the time left, and a call made after it is refused. An
      # inner deadline never outlasts an outer one.
      def deadline(seconds)
        raise ArgumentError, "a deadline is a positive number of seconds" unless seconds.is_a?(Numeric) && seconds.positive? && seconds.finite?

        outer = ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline]
        ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline] = [ outer, monotonic + seconds ].compact.min
        begin
          yield
        ensure
          ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline] = outer
        end
      end

      private
        # Every attribute of Current goes, a new one too, but for the zone and what `kept` says. A question asked inside another extension's
        # is the Core's hand-over, as an event to its subscriber is.
        def answering(name, **kept, &)
          raise ArgumentError, "an extension answers under its own name, not #{name.inspect}" unless Manifest::NAME.match?(name.to_s)

          nothing = ::Current.defaults.keys.excluding(:zone).index_with(nil)
          ::Current.set({ **nothing, **kept, actor_kind: EXTENSION_ACTOR_KIND, actor_name: name.to_s }) { ::ActiveRecord::Base.while_preventing_writes(&) }
        rescue StandardError => error
          raise ChangeRefused.of_a_write(error, extension: name.to_s) || error
        end

        # The seconds a call may wait: the caller's, the time left before the deadline, or Outbound's default.
        def bounded(timeout)
          left = ActiveSupport::IsolatedExecutionState[:brain_extensions_deadline]&.then { it - monotonic }
          raise DeadlinePassed, "the deadline passed before the call" if left && left <= 0

          [ timeout, left ].compact.min || ::Outbound::READ_TIMEOUT
        end

        def monotonic
          Process.clock_gettime(Process::CLOCK_MONOTONIC)
        end

        # The records of these codes, of the types of the extensions that are on, by the type's entry.
        def owned(codes)
          codes.filter_map { ::Codes.parse(it) }.uniq.group_by { registry.record_type_with_prefix(::Codes.split(it).first) }
            .select { |entry, _| entry && !entry.declared? && on?(entry.extension) }
            .map { |entry, same| [ entry, asking(entry.extension) { entry.attributes[:model].constantize.where(code: same).to_a } ] }
        end

        # An event of a record as an extension reads it: one of Brain 2's may be two of Brain's.
        def told(model, event)
          seen = Event.from(event)
          return [ seen ] unless seen.action.start_with?("v2_")

          model.retell(event).map { |action, particulars| seen.with(action:, particulars: JSON.parse(particulars.to_json, freeze: true)) }
        end

        # A frozen hash of the fields the record type's manifest exports.
        def exported(entry, record)
          fields = registry.manifest(entry.extension).exports.dig("records", entry.key).to_a
          JSON.parse(fields.index_with { record.public_send(it) }.to_json, freeze: true)
        end

        # The slot's key, or the extension's own for its own host, which goes as a bearer header over any `Authorization` the extension set.
        def key_for(manifest, purpose, url, slot)
          return own_key(manifest, url) if purpose.to_s == manifest.own_purpose && slot.to_s == ::Extension::Network::SECRET
          return tried_key(manifest, url) if purpose.to_s == ::Outbound::Policy::SERVER_TEST && slot.to_s == ::MemorySetup::SERVER

          unless ::Outbound::Policy::MEMORY_SLOTS[purpose.to_s] == slot.to_s
            raise Refused.new(:secret_foreign, field: "secret", extension: manifest.name, purpose: purpose.to_s, slot: slot.to_s)
          end
          refuse_unless_the_memory(manifest, :not_the_provider, field: "secret")

          key = local_decider?(slot) ? local_decider_key(manifest, url, slot) : owner_key(manifest, url, slot)
          raise Refused.new(:secret_missing, field: "secret", extension: manifest.name, slot: slot.to_s) if key.blank?

          key
        end

        # The extension's own key, only over `https`, on its own port, to the host its manifest names for it (R8).
        def own_key(manifest, url)
          uri = secret_destination(url)
          unless uri && uri.port == URI::HTTPS.default_port && uri.hostname.downcase == manifest.credential
            raise Refused.new(:credential_host, field: "secret", extension: manifest.name, host: uri&.hostname.to_s)
          end

          ::Extension.find_by(name: manifest.name)&.key_value || raise(Refused.new(:credential_missing, field: "secret", extension: manifest.name))
        end

        # The key of the server he is trying, only to that address.
        def tried_key(manifest, url)
          key = ::Memory::OtherServer.trial.key if ::Memory::OtherServer.trying?(url)
          key.presence || raise(Refused.new(:secret_host, field: "secret", extension: manifest.name, slot: ::MemorySetup::SERVER, host: URI(url).host))
        end

        # The key of the server that is not Brain's, only to the address he gave with it: read as the call leaves, so one that he changed
        # meanwhile gets no other's. The extension names no secret for it, and never sees one.
        def other_server_key(manifest, url)
          key = ::MemorySetup.server_key if ::MemorySetup.current.server_at?(url)
          key || raise(Refused.new(:secret_host, field: "secret", extension: manifest.name, slot: ::MemorySetup::SERVER, host: URI(url).host))
        end

        def local_decider?(slot)
          slot.to_s == "decider" && ::MemorySetup.current.provider_of("decider") == "local"
        end

        # The owner's key for the slot, only over `https` to a host of the provider he chose for it.
        def owner_key(manifest, url, slot)
          uri = secret_destination(url)
          unless uri && ::MemorySetup.current.hosts_of(slot).include?(uri.hostname.downcase) && uri.port == ::MemorySetup.current.port_of(slot)
            raise Refused.new(:secret_host, field: "secret", extension: manifest.name, slot: slot.to_s, host: uri&.hostname.to_s)
          end

          ::Credential.find_by(key: ::MemorySetup.credential_key(slot))&.value
        end

        # The local decider's key is Brain's own, from its 0600 env file (Memory::Runtime::Mlx), and goes only to the
        # address the runtime gave the decider, exactly: plain `http` on 127.0.0.1 at its port, no other loopback port
        # (Brain's other services, the owner's) and no other name for this machine. A key file that cannot be read refuses.
        def local_decider_key(manifest, url, slot)
          decider = ::Memory::Runtime.new.decider
          uri = local_destination(url)
          unless uri && url.to_s.start_with?("#{decider.url}/") && uri.host == "127.0.0.1" && uri.port == decider.port
            raise Refused.new(:secret_host, field: "secret", extension: manifest.name, slot: slot.to_s, host: uri&.hostname.to_s)
          end

          decider.key
        rescue ::Run::Failure
          raise Refused.new(:secret_missing, field: "secret", extension: manifest.name, slot: slot.to_s)
        end

        def local_destination(url)
          uri = URI.parse(url.to_s)
          uri if uri.instance_of?(URI::HTTP) && uri.userinfo.nil?
        rescue URI::InvalidURIError
          nil
        end

        def secret_destination(url)
          uri = URI.parse(url.to_s)
          uri if uri.is_a?(URI::HTTPS) && uri.hostname.present? && uri.userinfo.nil?
        rescue URI::InvalidURIError
          nil
        end

        def refuse_undeclared_purpose(manifest, purpose)
          if manifest.purposes.exclude?(purpose.to_s)
            raise Refused.new(:outbound_undeclared, field: "outbound", extension: manifest.name, purpose: purpose.to_s)
          end
        end

        # The memory server that is not Brain's, and one he is trying, are for the extension that gives the memory and no other (P5-14): his
        # yes was to that one, and no page says what another would send there, with his key. Outbound refuses any other host.
        def refuse_anothers_memory(manifest, purpose, url)
          asked = purpose.to_s
          his = asked == ::Outbound::Policy::SERVER_TEST || (asked == ::Outbound::Policy::SERVER && ::MemorySetup.current.server_at?(url))

          refuse_unless_the_memory(manifest, :not_the_memory, field: "outbound") if his
        end

        # So are the providers he chose for the memory, with a key (`key_for`) or without one. On this computer, where nothing leaves, another
        # may call, with no key.
        def refuse_anothers_provider(manifest, purpose, url)
          if ::Outbound::Policy::TO_PROVIDERS.include?(purpose.to_s) && !on_this_computer?(url)
            refuse_unless_the_memory(manifest, :not_the_provider, field: "outbound")
          end
        end

        def refuse_unless_the_memory(manifest, reason, field:)
          raise Refused.new(reason, field:, extension: manifest.name) unless manifest.name == ::Memory.extension
        end

        # An address that cannot be read is nowhere, and so not here.
        def on_this_computer?(url)
          uri = URI.parse(url.to_s)
          uri.hostname.present? && ::Outbound::Destination.new(uri).local?
        rescue URI::InvalidURIError
          false
        end

        def refuse_off(manifest)
          unless ::Extension.on.exists?(name: manifest.name)
            raise Refused.new(:extension_off, field: "name", extension: manifest.name)
          end
        end

        # An extension at work is judged as itself, never by the name it gives (R7).
        def refuse_anothers_name(name)
          if (actor = ::Current.acting_extension) && actor != name.to_s
            raise Refused.new(:identity_taken, field: "name", extension: actor, other: name.to_s)
          end
        end

        # A command's call runs in a transaction, and a read or a plan where every write is refused; a routine, which `run`
        # names a command too, runs in neither.
        def refuse_in_command(manifest)
          if ::Current.command && (ActiveRecord::Base.current_transaction.open? || ActiveRecord::Base.connection.preventing_writes?)
            raise Refused.new(:outbound_in_command, field: "command", extension: manifest.name, command: ::Current.command)
          end
        end

        def refuse_unless_on(name)
          refuse_off(registry.manifest(name) || raise(Refused.new(:not_loaded, field: "name", extension: name.to_s)))
        end

        # Another extension's command runs only when that one's manifest exports it (spec/11 §5.1).
        def refuse_unexported(command, actor)
          if command.extension != actor && registry.manifest(command.extension).exports["commands"].to_a.exclude?(command.key)
            raise Refused.new(:command_not_exported, field: "command", extension: actor, owner: command.extension, command: command.key)
          end
        end

        def refuse_undeclared_types(entry, records)
          if (type = records.map(&:type).find { entry.attributes[:types].exclude?(it) })
            raise Refused.new(:import_type_undeclared, field: "type", extension: entry.extension, type: type.to_s)
          end
        end

        def refuse_unattended(name)
          if ::Current.presence == "unattended"
            raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "#{name}_import")
          end
        end
    end

    self.registry = Registry.new
  end
end
