module Brain
  module Extensions
    module Declarative
      # What a reading is asked of (Snapshot): the choice and, for that choice, the one field that says of what. Its document is what the
      # record is to keep, whole: the asking in the one form it has, and what is Brain's to write, the title, the day and what it read.
      class Asking
        def initialize(type, asked)
          @type, @snapshot, @asked = type, type.snapshot, asked.compact_blank
          @option = @asked[@snapshot.by]
        end

        def document
          given = judged
          read = ::Extension::Snapshot.take(reading.name, given[reading.from])
          refuse :snapshot_future if read.future?

          title = read.title.truncate(@type.fields[@snapshot.title].max, omission: "…")
          { **given, reading.from => read.subject, @snapshot.title => title }.compact.tap { ::ExtensionRecord.refuse_unfit(:created, @type, it, only: []) }
            .merge(Snapshot::KEY => read.to_h)
        end

        private
          def reading = @snapshot.readings.fetch(@option)

          # The asking alone, as a record that fits: what it names is there, and it says nothing the choice does not ask.
          def judged
            given = @type.tidy({ **@asked, @snapshot.title => "-", @snapshot.day => ::Current.today.iso8601 })
            ::ExtensionRecord.refuse_unfit(:created, @type, given)
            (extra = (@asked.keys - [ @snapshot.by, reading.from ]).first) && refuse(:snapshot_unasked, extra)
            refuse :field_missing if reading.from && !given.key?(reading.from)
            given
          end

          def refuse(reason, field = reading.from)
            raise ::ExtensionRecord.refusal(:created, reason, field:, name: field, option: @type.texts.dig("options", @snapshot.by, @option))
          end
      end
    end
  end
end
