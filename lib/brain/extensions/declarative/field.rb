module Brain
  module Extensions
    module Declarative
      # One field of a RecordType: its type, one of a closed list, and what that type takes.
      class Field
        include Part

        TYPES = { "text" => %w[ max ], "integer" => %w[ min max ], "money" => [], "boolean" => [], "date" => [], "choice" => %w[ options ], "link" => %w[ to ] }.freeze
        # What a field may not be called: what the command layer and a form keep for themselves, what the CLI takes for its
        # own, and what a command of a package takes beside its fields. The columns of the records' table are kept too (`columns`).
        RESERVED = [ *%w[ quote gate reason prov source code clear limit after action controller format path ],
          *%w[ authenticity_token commit _method utf8 return_to ], *Cli::Arguments::OWN, *Cli::Arguments::SECRETS ].freeze

        TEXT_MAX = 500
        INTEGER_MAX = 999_999_999_999
        MAX_OPTIONS = 40
        LINK_MAX = 40
        # Money is a decimal text, never a float: "42.50".
        MONEY = '\A-?(?:0|[1-9][0-9]{0,11})\.[0-9]{2}\z'.freeze

        # The format alone lets a space or a line break before the day.
        DATE = '\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z'.freeze

        # What Brain computes or records of each record, as the table has it today, so a column that comes later is kept with no
        # list to change. None before the first migration, when there is no record either.
        def self.columns
          table = ::ExtensionRecord.table_name
          ApplicationRecord.with_connection { |connection| connection.data_source_exists?(table) ? connection.columns(table).map(&:name) : [] }
        rescue ActiveRecord::ActiveRecordError
          []
        end

        def self.kept?(name, columns) = RESERVED.include?(name) || columns.include?(name)

        attr_reader :name, :type, :required, :min, :max, :options, :to

        def initialize(name, declared, at:, columns: self.class.columns)
          @name = name
          refuse_at at if self.class.kept?(name, columns) || !declared.is_a?(Hash) || !TYPES.key?(declared["type"])

          @type = declared["type"]
          mapping(declared, at, known: [ "type", "required", *TYPES.fetch(type) ])
          @required = declared.fetch("required", false)
          refuse_at at + [ "required" ] unless required.in?([ true, false ])
          take_bounds(declared, at)
          @options = declared["options"]
          refuse_at at + [ "options" ] if type == "choice" && !options?
          @to = declared["to"]
          refuse_at at + [ "to" ] if type == "link" && !(to.is_a?(String) && Points::PREFIX.match?(to))
          @judge = JSONSchemer.schema(property)
          freeze
        end

        # Its place in the document's JSON Schema.
        def property
          case type
          when "integer" then { "type" => "integer", "minimum" => min, "maximum" => max }
          when "money" then { "type" => "string", "pattern" => MONEY }
          when "boolean" then { "type" => "boolean" }
          when "date" then { "type" => "string", "format" => "date", "pattern" => DATE }
          when "choice" then { "type" => "string", "enum" => options }
          else { "type" => "string", "maxLength" => max }
          end
        end

        # The same as a param of a command (Commands::Declaration).
        def param
          case type
          when "integer" then { type: :integer, min:, max: }
          when "boolean", "date" then { type: type.to_sym }
          when "choice" then { type: :string, enum: options }
          else { type: :string, max: }
          end
        end

        # A value that fits, for the example the catalog shows.
        def sample
          case type
          when "integer" then 1.clamp(min, max)
          when "money" then "42.50"
          when "boolean" then true
          when "date" then "2026-12-01"
          when "choice" then options.first
          when "link" then ::Codes::WIDTHS.key?(to) ? ::Codes.make(to, 1) : "#{to}-0001"
          else "Broa de fubá".first(max)
          end
        end

        # What a formula has of it (Formula): its type there, and a value as one. A record may keep what the field took before and
        # does not now: that is no value to work with, whatever it is.
        def operand_type = { "integer" => :number, "money" => :number, "boolean" => :boolean, "date" => :date }.fetch(type, :text)

        def operand(value)
          return if value.nil?
          raise Formula::Failed, :unfit unless takes?(value)

          case type
          when "integer", "money" then value.to_r
          when "date" then Date.strptime(value, "%Y-%m-%d")
          else value
          end
        end

        # What the refusal of a value that does not fit needs to say.
        def bounds = { min:, max:, to:, options: options&.join(", ") }

        private
          # The document's own judge, for this one value; a link's kind is asked beside it, as when it is written.
          def takes?(value)
            (!value.is_a?(String) || value.valid_encoding?) && @judge.valid?(value) && (type != "link" || ::Codes.split(value)&.first == to)
          end

          def take_bounds(declared, at)
            low, high = type == "integer" ? [ -INTEGER_MAX, INTEGER_MAX ] : [ 1, Commands::Declaration::MAX_LENGTH ]
            @min = declared.fetch("min", (low if type == "integer"))
            @max = declared.fetch("max", { "text" => TEXT_MAX, "integer" => high }.fetch(type, LINK_MAX))
            refuse_at at + [ "max" ] unless max.is_a?(Integer) && max.between?(low, high)
            refuse_at at + [ "min" ] if type == "integer" && !(min.is_a?(Integer) && min.between?(low, max))
          end

          def options?
            options.is_a?(Array) && options.size.between?(1, MAX_OPTIONS) && options.uniq == options && options.all? { it.is_a?(String) && NAME.match?(it) }
          end

          def file = RecordType::FILE
      end
    end
  end
end
