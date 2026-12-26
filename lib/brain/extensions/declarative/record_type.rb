module Brain
  module Extensions
    module Declarative
      # A type of record a package declares in `records.yml` (P7-01c, ADR-0030 item 11): its code prefix, the version of its
      # fields, the field that names a record, and the fields. It judges a document, by the JSON Schema it makes of them, and
      # holds the package's words for them. What it does not know refuses the package.
      class RecordType
        include Part

        FILE = "records.yml"
        KEYS = %w[ prefix schema_version title fields ].freeze
        LATER = %w[ states computed ].freeze
        # How a value of each kind of field is refused (extension_records.refusals).
        WRONG = %i[ field_text field_integer field_money field_boolean field_date field_choice field_link ].index_by { it.to_s.delete_prefix("field_") }.freeze
        MAX_TYPES = 16
        MAX_FIELDS = 40

        class << self
          # Every type of the file, by name.
          def all(document, extension:)
            document.map { |name, declared| new(name, declared, extension:) }.freeze
          end
        end

        attr_reader :name, :extension, :prefix, :schema_version, :title, :fields

        def initialize(name, declared, extension:)
          @name, @extension = name, extension
          declared = mapping(declared, [ name ], known: KEYS, later: LATER)
          @prefix, @schema_version, @title = declared.values_at("prefix", "schema_version", "title")
          refuse_at [ name, "prefix" ] unless prefix.is_a?(String) && Points::PREFIX.match?(prefix)
          refuse_at [ name, "schema_version" ] unless schema_version.is_a?(Integer) && schema_version.between?(1, 1_000_000)

          columns = Field.columns
          @fields = named(declared["fields"], [ name, "fields" ], max: MAX_FIELDS).to_h { |field, spec| [ field, Field.new(field, spec, at: [ name, "fields", field ], columns:) ] }.freeze
          refuse_at [ name, "title" ] unless fields[title]&.then { it.type == "text" && it.required }
          @judge = JSONSchemer.schema(schema)
        end

        def links = fields.values.select { it.type == "link" }

        # The names of the fields no record is without.
        def required = fields.values.select(&:required).map(&:name)

        # The keys its texts have to have, no more and no fewer (Texts).
        def wording
          choices = fields.values.select { it.type == "choice" }
          { "name" => true, "fields" => fields.transform_values { true }, "options" => choices.to_h { [ it.name, it.options.index_with(true) ] }.presence }.compact
        end

        # The package's words, once they were judged.
        attr_accessor :texts

        def label = texts.fetch("name")

        def schema
          { "type" => "object", "properties" => fields.transform_values(&:property), "required" => required, "additionalProperties" => false }
        end

        # The values as a document keeps them: an empty one is not kept, and a link has its code in the current form. A text
        # stays as it was written.
        def tidy(values)
          values.to_h { |name, value| [ name.to_s, value ] }.reject { |_, value| value.nil? || (value.is_a?(String) && value.blank?) }
            .to_h { |name, value| [ name, fields[name]&.type == "link" ? ::Codes.parse(value) || value : value ] }
        end

        # The first thing in the document that does not fit: [ the refusal's key, the field, what its words need ]; or nil.
        def problem_in(document)
          error = @judge.validate(document).first or return
          name = error.dig("details", "missing_keys")&.first || error["data_pointer"].delete_prefix("/")

          case error["type"]
          when "required" then [ :field_missing, name, {} ]
          when "schema" then [ :field_unknown, name, {} ]
          when "maxLength" then [ :field_long, name, { max: error["schema"]["maxLength"] } ]
          else [ WRONG.fetch(fields[name].type), name, fields[name].bounds ]
          end
        end

        private
          def file = FILE
      end
    end
  end
end
