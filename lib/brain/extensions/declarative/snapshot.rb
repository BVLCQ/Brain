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
        # The readings there are, each with the type of field that says of what, and what of the Core it reads (`reads`).
        READINGS = {
          "week" => { of: { type: "date" }, reads: %w[ planning tasks decisions wins ] },
          "month" => { of: { type: "date" }, reads: %w[ planning tasks decisions wins ] },
          "project" => { of: { type: "link", to: "PROJ" }, reads: %w[ people planning tasks decisions wins ] },
          "person" => { of: { type: "person" }, reads: %w[ people planning tasks decisions ] },
          "overview" => { reads: %w[ planning tasks decisions wins ] }
        }.freeze

        # What one option of the choice is: the reading, and the field that says of what; nil for one that is of everything.
        Reading = Data.define(:name, :from)

        # `by` is the choice, `title` and `day` the fields that are Brain's to write, and `readings` what each option is.
        attr_reader :by, :title, :day, :readings

        def initialize(declared, at:, title:, fields:)
          @fields, @title = fields, title
          declared = mapping(declared, at, known: KEYS)
          @by, @day = declared.values_at("by", "day")
          refuse_at at + [ "by" ] unless fields[by]&.then { it.type == "choice" && it.required }
          refuse_at at + [ "day" ] unless fields[day]&.type == "date"

          of = declared["of"]
          refuse_at at + [ "of" ] unless of.is_a?(Hash) && of.keys.sort == fields[by].options.sort
          @readings = fields[by].options.index_with { reading(of[it], at + [ "of", it ]) }.freeze
          freeze
        end

        # The fields Brain writes, and those a reading is asked for with.
        def brains = [ title, day ]
        def asked = [ by, *readings.values.filter_map(&:from).uniq ]
        def fields = brains + asked

        # Whether the field is asked for when the choice is this one: the first of them, as the form opens.
        def asks?(field, option) = field == by || readings[option.presence || readings.keys.first]&.from == field

        # The options a field is asked for with.
        def options_of(field) = readings.select { |_, reading| reading.from == field }.keys

        # The areas of the Core it reads, which the manifest says too (Package).
        def reads = readings.values.flat_map { READINGS.fetch(it.name)[:reads] }.uniq

        # The params of the asking, with what the form draws: the choice, and each field while its option is the one chosen.
        def params(typed)
          asked.to_h do |name|
            from = readings.values.find { it.from == name }
            offered = -> { ::Extension::Snapshot.offered(from.name) } if from && @fields[name].type != "person"
            asking = { asked: ->(values) { asks?(name, values[by]) }, asked_by: { by => options_of(name) } } if from
            [ name, { **typed.fetch(name), required: name == by, **({ input: :select, choices: offered } if offered), **asking.to_h } ]
          end
        end

        # What the catalog shows of an asking.
        def example(fields)
          option, reading = readings.first
          { by => option, reading.from => (fields[reading.from].sample if reading.from) }.compact
        end

        private
          def reading(declared, at)
            declared = mapping(declared, at, known: %w[ read from ])
            name, from = declared.values_at("read", "from")
            refuse_at at + [ "read" ] unless READINGS.key?(name)

            wanted = READINGS.fetch(name)[:of]
            field = @fields[from]
            fits = wanted.nil? ? from.nil? : field && !field.required && brains.exclude?(from) && field.type == wanted[:type] && field.to == wanted[:to]
            refuse_at at + [ "from" ] unless fits
            Reading.new(name:, from:)
          end

          def file = RecordType::FILE
      end
    end
  end
end
