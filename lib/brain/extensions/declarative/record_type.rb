module Brain
  module Extensions
    module Declarative
      # A type of record a package declares in `records.yml` (P7-01c, ADR-0030 item 11): its code prefix, the version of its
      # fields, the field that names a record, and the fields. It judges a document, by the JSON Schema it makes of them, and
      # holds the package's words for them. What it does not know refuses the package.
      class RecordType
        include Part

        FILE = "records.yml"
        KEYS = %w[ prefix schema_version title fields states moves computed snapshot ].freeze
        # How a value of each kind of field is refused (extension_records.refusals).
        WRONG = %i[ field_text field_integer field_money field_boolean field_date field_choice field_link field_person ].index_by { it.to_s.delete_prefix("field_") }.freeze
        MAX_TYPES = 16
        MAX_FIELDS = 40

        class << self
          # Every type of the file, by name.
          def all(document, extension:, official: false)
            document.map { |name, declared| new(name, declared, extension:, official:) }.freeze
          end
        end

        # `moves` is the state machine (Moves), nil for a type with none; `computed` what Brain works out of a record, by name.
        # `snapshot` says that it is a reading of Brain's (Snapshot), and which.
        attr_reader :name, :extension, :prefix, :schema_version, :title, :fields, :moves, :computed, :snapshot

        def initialize(name, declared, extension:, official: false)
          @name, @extension, @official = name, extension, official
          declared = mapping(declared, [ name ], known: KEYS)
          @prefix, @schema_version, @title = declared.values_at("prefix", "schema_version", "title")
          refuse_at [ name, "prefix" ], :prefix unless prefix.is_a?(String) && Points::PREFIX.match?(prefix)
          refuse_at [ name, "schema_version" ], :number, min: 1, max: 1_000_000 unless schema_version.is_a?(Integer) && schema_version.between?(1, 1_000_000)

          @fields = named(declared["fields"], [ name, "fields" ], max: MAX_FIELDS).to_h { |field, spec| [ field, Field.new(field, spec, at: [ name, "fields", field ]) ] }.freeze
          refuse_at [ name, "title" ], :title_field, known: Declarative.listed(fields.values.select { titles?(it) }.map(&:name)) unless fields[title]&.then { titles?(it) }
          @moves = Moves.read(declared, at: [ name ])
          @computed = declared.key?("computed") ? computed_of(declared["computed"]) : {}.freeze
          @snapshot = Snapshot.new(declared["snapshot"], at: [ name, "snapshot" ], title:, fields:) if declared.key?("snapshot")
          @judge = JSONSchemer.schema(schema)
        end

        def links = fields.values.select { it.type == "link" }

        def people = fields.values.select { it.type == "person" }

        # The fields a command that changes a record may take: what Brain read, and of what, is changed by reading it again.
        def writable = fields.keys - (snapshot ? snapshot.fields : [])

        # The names of the fields no record is without.
        def required = fields.values.select(&:required).map(&:name)

        # The keys its texts have to have, no more and no fewer (Texts).
        def wording
          choices = fields.values.select { it.type == "choice" }
          { "name" => true, "fields" => fields.transform_values { true }, "options" => choices.to_h { [ it.name, it.options.index_with(true) ] }.presence,
            "states" => moves&.states&.index_with(true), "moves" => moves&.names&.index_with(true), "computed" => computed.transform_values { true }.presence }.compact
        end

        # The package's words, once they were judged.
        attr_accessor :texts

        def label = texts.fetch("name")

        # A word of the package's in a sentence of Brain's: in the quotation marks that say it is not Brain's, unless the package is.
        def worded(word) = @official || word.nil? ? word : "“#{word}”"

        # A field as the page names it, for a sentence a person reads; by its own name when it is none of the package's.
        def field_label(field) = texts.dig("fields", field) || field

        # A state by its label; by its own name when the package has it no more.
        def state_label(state) = texts.dig("states", state) || state

        def schema
          { "type" => "object", "properties" => fields.transform_values(&:property), "required" => required, "additionalProperties" => false }
        end

        # The values as a document keeps them: an empty one is not kept, a link has its code in the current form, and a whole
        # number is one (JSON's 3.0 is an integer by its schema). A text stays as it was written.
        def tidy(values)
          values.to_h { |name, value| [ name.to_s, value ] }.reject { |_, value| value.nil? || (value.is_a?(String) && value.blank?) }
            .to_h { |name, value| [ name, kept_as(fields[name]&.type, value) ] }
        end

        # The first thing in the document that does not fit: [ the refusal's key, the field, what its words need ]; or nil.
        def problem_in(document)
          error = @judge.validate(document.except(Snapshot::KEY)).first or return
          name = error.dig("details", "missing_keys")&.first || error["data_pointer"].delete_prefix("/")

          case error["type"]
          when "required" then [ :field_missing, name, {} ]
          when "schema" then [ :field_unknown, name, {} ]
          when "maxLength" then [ :field_long, name, { max: error["schema"]["maxLength"] } ]
          else [ WRONG.fetch(fields[name].type), name, fields[name].bounds ]
          end
        end

        # What Brain works out of a record's fields and state: the values by name, and why each one that has no answer has none.
        def compute(document, state)
          today, failed = ::Current.today, {}
          values = Hash.new { |known, name| known[name] = fields.key?(name) ? fields[name].operand(document[name]) : state }.to_proc
          answers = computed.transform_values do |computed|
            computed.value(values, today:)
          rescue Formula::Failed => failure
            failed[computed.name] = failure.reason.to_s
            nil
          end

          [ answers, failed ]
        end

        private
          def titles?(field) = field.type == "text" && field.required

          def kept_as(type, value)
            case type
            when "link" then ::Codes.parse(value) || value
            when "person" then ::Person.find_by(slug: value)&.survivor&.slug || value
            when "integer" then value.is_a?(Float) && value.finite? && value == value.to_i ? value.to_i : value
            else value
            end
          end

          # A formula names the fields and the state, and no other formula. A name is one of the package's fields' or its own.
          def computed_of(declared)
            names = fields.transform_values(&:operand_type)
            names["state"] = :text if moves

            named(declared, [ name, "computed" ], max: Computed::MAX_COMPUTED).to_h do |key, spec|
              at = [ name, "computed", key ]
              refuse_at at, :computed_taken if fields.key?(key)
              refuse_at at, :field_reserved, value: key if Field.kept?(key)
              [ key, Computed.new(key, spec, at:, names:) ]
            end.freeze
          end

          def file = FILE
      end
    end
  end
end
