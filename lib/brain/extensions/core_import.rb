module Brain
  module Extensions
    # The Core's import entry (spec/09, spec/11 §3): how `brain2_import` writes the Core's own Brain 2 records, as each
    # extension's import entry writes its own. Every write names the importing extension as an `import` actor, nobody
    # present is refused, and all of it runs in the caller's transaction, so a failure anywhere undoes the import. It
    # writes only into a fresh database: Brain 2 and Brain 3 never share data (C-08).
    module CoreImport
      extend self

      # The owner, at his own terminal (`bin/rails import:check`, spec/09 §5), when nobody else is present yet.
      def at_the_terminal(&)
        ::Current.presence ? yield : ::Current.set(presence: "owner", &)
      end

      # Installs the official extensions whose records the import brings, so their import entries can turn them on.
      def install(names)
        names.each do |name|
          manifest = registry.manifest(name) || raise(Refused.new(:not_loaded, field: "name", extension: name.to_s))
          ::Extension.find_or_create_by!(name: manifest.name) { it.version = manifest.version }
        end
      end

      # The Core's records — people to sources — from the ledger records of the Core's types, the plan read from
      # goals.md, the plan log, the profile, the RAW files and the config. `left` is what the importer read there and has no
      # place for, which the report names. Returns what the check report counts.
      def write(records, plan:, plan_log:, profile:, settings:, originals:, by:, left: [])
        refuse_unattended
        refuse_stale

        as_import(by) do
          writer = ::Brain2::Writer.new(records.map { ImportRecord.from(it) }, plan:, plan_log:, profile:, settings:, originals:, left:)
          JSON.parse(writer.write.to_json, freeze: true)
        end
      end

      # After the extensions' records: the doc links that name them, and every Brain 2 event as history. The import's
      # events keep quiet (Event::Broadcastable), so once the whole import commits, the owner's open pages refresh once
      # (E-13); an import that rolls back sends nothing.
      def finish(records, by:)
        records = records.map { ImportRecord.from(it) }

        as_import(by) do
          ::Brain2::Writer.write_doc_links(records)
          ::Brain2::History.new(records).write
        end
        ::ActiveRecord.after_all_transactions_commit { ::Event.broadcast_refresh }
      end

      # Once all of it is written: every kind of record, as Brain 2 has it beside what is here, for the check report.
      def compare(records, plan:, plan_log:, settings:, left:)
        JSON.parse(::Brain2::Tally.new(records.map { ImportRecord.from(it) }, plan:, plan_log:, settings:, left:).to_h.to_json, freeze: true)
      end

      # What did not come as it was, each `{ "record", "rule" }`, once all of it is written: the Core's, the extensions' and the history's.
      def adjusted
        JSON.parse(::Brain2::Writer.adjusted.to_json, freeze: true)
      end

      # A number of Brain 2's `record` as an import entry writes it, a `:number`, a `:whole` one or `:minutes` (a duration, `2h` too).
      # One that does not read is nil, and the report names it with its `field`, in the owner's words: a column would take `2h` for 2.
      def number(value, as:, record:, field:)
        raise ArgumentError, "unknown number: #{as}" unless as.in?(%i[ number whole minutes ])

        ::Brain2::Value.public_send(as, value) || ::Brain2::Writer.unread(record, field) unless value.nil?
      end

      # Whether Brain 2 takes a value for a yes: `0` and an empty text are none.
      def on?(value) = ::Brain2::Value.on?(value)

      # What the block finds in this Brain for a `field` of Brain 2's `record`. A person or an area it does not find stops the import by
      # the record and the field, in the owner's words, never by the name typed there: an agent reads a run's messages.
      def known(record:, field:)
        yield
      rescue Brain::Error::NotFound, Brain::Error::Ambiguous
        raise Refused.new(:import_value_unknown, field: "ledger", record: record.to_s, name: field)
      end

      # An event that names a record the ledger never created, as an import entry finds it: it stops the import, and is named.
      def refuse_broken(record)
        raise Refused.new(:import_event_broken, field: "ledger", seq: record.seq.to_s, type: record.type.to_s, id: record.id.to_s)
      end

      # Takes back out of Active Storage the files an import copied, once its transaction has rolled back; after a commit,
      # forgets them.
      def discard_files
        ::Brain2::Writer.uploaded.each { ::ActiveStorage::Blob.service.delete(it) }
      ensure
        keep_files
      end

      def keep_files
        ::Brain2::Writer.forget
      end

      # A Brain 2 source as Brain names it: the code of the original a RAW path (or its artifact's vault path) was copied
      # into (E-17), or the source as it came (`chat`, a URL).
      def source(value)
        ::Brain2::Writer.source_of(value.to_s).presence
      end

      # What the check report shows (spec/09 §3), read from what the import wrote.
      def numbers
        JSON.parse(::Brain2::Numbers.new.to_h.to_json, freeze: true)
      end

      private
        def registry
          Brain::Extensions.registry
        end

        def as_import(by, &)
          ::Current.set(actor_kind: IMPORT_ACTOR_KIND, actor_name: by.to_s, &)
        end

        def refuse_unattended
          if ::Current.presence.blank? || ::Current.presence == "unattended"
            raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "brain2_import")
          end
        end

        def refuse_stale
          raise Refused.new(:import_not_fresh, field: "database") if ::Brain2::Import.records?
        end
    end
  end
end
