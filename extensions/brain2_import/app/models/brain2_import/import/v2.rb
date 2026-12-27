module Brain2Import
  module Import
    # Imports a Brain 2 instance once (C-07, spec/09), into a fresh database (C-08: the two never share data). The whole
    # instance is read first; then, in one transaction, the Core's records go through Brain::Extensions::CoreImport and
    # each extension's through its import entry (Brain::Extensions.import, which turns the extension on), the doc links
    # after the records they name, and every Brain 2 event last, as `v2_<type>` history with its envelope. Any failure
    # undoes all of it: there is no partial import. The Brain 2 folder is only read.
    class V2
      BY = "brain2_import"

      attr_reader :instance, :result

      def self.run(folder)
        new(folder).run
      end

      def initialize(folder)
        @instance = Instance.new(folder)
      end

      # With a block, calls it with the result as the last thing the transaction does: what it raises undoes the import too.
      def run
        ledger = instance.ledger
        extensions = Ledger::EXTENSIONS.index_with { ledger.for(it) }.select { |_, records| records.any? }

        Brain::Extensions::Record.transaction do
          Brain::Extensions::CoreImport.install(extensions.keys)
          core = Brain::Extensions::CoreImport.write(ledger.for("core"), **instance.to_h, by: BY)
          imported = extensions.to_h { |name, records| [ name, Brain::Extensions.import(name, records, by: BY) ] }
          Brain::Extensions::CoreImport.finish(ledger.records, by: BY)
          core = core.merge("adjusted" => Brain::Extensions::CoreImport.adjusted)
          compared = Brain::Extensions::CoreImport.compare(ledger.records, **instance.to_h.except(:originals, :profile))

          @result = { core:, compared:, extensions: imported, skipped_files: instance.skipped_files, events: ledger.counts, legacy_codes: ledger.legacy_codes,
            conflicts: ledger.conflicts }
          yield @result if block_given?
        end
        Brain::Extensions::CoreImport.keep_files
        self
      rescue StandardError
        Brain::Extensions::CoreImport.discard_files
        raise
      end
    end
  end
end
