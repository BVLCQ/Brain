module Brain
  module Extensions
    module Declarative
      # What makes a type of record a reading of Brain's (P7-02, ADR-0030 item 36): `snapshot` in `records.yml`. A field of the record
      # chooses one of Brain's readings, and another says of what; Brain works it out, names the record, dates it and keeps what it read.
      # The package says which reading, and never how: no field, param or formula of it is a number of the Core's.
      class Snapshot
        include Part

        # Where the document keeps what was read: a name no field may have (Part::NAME).
        KEY = "_snapshot"
        KEYS = %w[ by day of ].freeze
        # The readings there are, each with the type of field that says of what, and what of the Core it reads (`reads`). A `period` is of two
        # of those fields, the first day and the last; `text` is the kind of what an agent writes of the same days (Narrative).
        READINGS = {
          "week" => { of: { type: "date" }, reads: %w[ planning tasks decisions wins ], text: "week" },
          "month" => { of: { type: "date" }, reads: %w[ planning tasks decisions wins ], text: "recap" },
          "period" => { of: { type: "date" }, ends: true, reads: %w[ planning tasks decisions wins ] },
          "project" => { of: { type: "link", to: "PROJ" }, reads: %w[ people planning tasks decisions wins ] },
          "person" => { of: { type: "person" }, reads: %w[ people planning tasks decisions ] },
          "overview" => { reads: %w[ planning tasks decisions wins ] }
        }.freeze

        # What the manifest says it reads, for a reading that takes the agent's text with it.
        TEXTS = "narratives"

        # What one option of the choice is: the reading, and the field that says of what, nil for one that is of everything; `to` is the field
        # of a period's last day, and `text` the kind of the agent's text it takes, when the package asks for it.
        Reading = Data.define(:name, :from, :to, :text) do
          def asked = [ from, to ].compact
          def reads = [ *READINGS.fetch(name)[:reads], *(TEXTS if text) ]
        end

        # `by` is the choice, `title` and `day` the fields that are Brain's to write, and `readings` what each option is.
        attr_reader :by, :title, :day, :readings

        def initialize(declared, at:, title:, fields:)
          @fields, @title = fields, title
          declared = mapping(declared, at, known: KEYS)
          @by, @day = declared.values_at("by", "day")
          refuse_at at + [ "by" ], :snapshot_by, known: listed { it.type == "choice" && it.required } unless fields[by]&.then { it.type == "choice" && it.required }
          refuse_at at + [ "day" ], :snapshot_day, known: listed { it.type == "date" } unless fields[day]&.type == "date"

          of = declared["of"]
          refuse_at at + [ "of" ], :snapshot_of, by:, known: Declarative.listed(fields[by].options) unless of.is_a?(Hash) && of.keys.sort == fields[by].options.sort
          @readings = fields[by].options.index_with { reading(of[it], at + [ "of", it ]) }.freeze
          refuse_shared_ends at + [ "of" ]
          freeze
        end

        # The fields Brain writes, and those a reading is asked for with.
        def brains = [ title, day ]
        def asked = [ by, *readings.values.flat_map(&:asked).uniq ]
        def fields = brains + asked

        # Whether the field is asked for when the choice is this one: the first of them, as the form opens.
        def asks?(field, option) = field == by || !!readings[option.presence || readings.keys.first]&.asked&.include?(field)

        # The options a field is asked for with.
        def options_of(field) = readings.select { |_, reading| reading.asked.include?(field) }.keys

        # What asks for a reading of one record, by the reading's name: the first option that is one. Nil when none is.
        def asking(read, subject)
          option, reading = readings.find { |_, reading| reading.name == read }
          { by => option, reading.from => subject } if reading
        end

        # The areas of the Core it reads, which the manifest says too (Package).
        def reads = readings.values.flat_map(&:reads).uniq

        # The kinds of an agent's text its readings take.
        def texts = readings.values.filter_map(&:text).uniq

        # The params of the asking, with what the form draws: the choice, and each field while its option is the one chosen.
        def params(typed)
          asked.to_h do |name|
            from = readings.values.find { it.asked.include?(name) }
            offered = -> { ::Extension::Snapshot.offered(from.name) } if from && from.to.nil? && @fields[name].type != "person"
            asking = { asked: ->(values) { asks?(name, values[by]) }, asked_by: { by => options_of(name) } } if from
            [ name, { **typed.fetch(name), required: name == by, **({ input: :select, choices: offered } if offered), **asking.to_h } ]
          end
        end

        # What the catalog shows of an asking.
        def example(fields)
          option, reading = readings.first
          { by => option, **reading.asked.index_with { fields[it].sample } }
        end

        private
          def reading(declared, at)
            declared = mapping(declared, at, known: %w[ read from to text ])
            name, from, to, text = declared.values_at("read", "from", "to", "text")
            refuse_outside at + [ "read" ], name, READINGS.keys unless READINGS.key?(name)

            known = READINGS.fetch(name)
            refuse_field at + [ "from" ], name, known[:of] unless fits?(from, known[:of])
            refuse_field at + [ "to" ], name, (known[:of] if known[:ends]), but: from unless fits?(to, (known[:of] if known[:ends])) && (to.nil? || to != from)
            refuse_at at + [ "text" ], :snapshot_text, known: READINGS.select { |_, reading| reading.key?(:text) }.keys.join(", ") unless text.nil? || text == false || (text == true && known.key?(:text))
            Reading.new(name:, from:, to:, text: (known[:text] if text))
          end

          # A field that is asked for, or one where the reading asks for none.
          def refuse_field(at, read, wanted, but: nil)
            refuse_at(at, :snapshot_no_field, read:) if wanted.nil?
            refuse_at at, :snapshot_field, type: [ wanted[:type], wanted[:to] ].compact.join(" to: "), known: listed { it.name != but && fits?(it.name, wanted) }
          end

          def listed(&) = Declarative.listed(@fields.values.select(&).map(&:name))

          # Whether the field says what the reading is of: none, for a reading that asks for none.
          def fits?(name, wanted)
            return name.nil? if wanted.nil?

            field = @fields[name]
            field && !field.required && brains.exclude?(name) && field.type == wanted[:type] && field.to == wanted[:to]
          end

          # The days of a period are typed, and those of a week or a month chosen among the ones there are: no field is both.
          def refuse_shared_ends(at)
            readings.select { |_, reading| reading.to }.each do |option, reading|
              refuse_at at + [ option ], :snapshot_shared if readings.except(option).values.flat_map(&:asked).intersect?(reading.asked)
            end
          end

          def file = RecordType::FILE
      end
    end
  end
end
