module Brain
  module Extensions
    module Declarative
      # One field of a RecordType: its type, one of a closed list, and what that type takes.
      class Field
        include Part

        TYPES = { "text" => %w[ max ], "integer" => %w[ min max ], "money" => [], "boolean" => [], "date" => [], "choice" => %w[ options ], "link" => %w[ to ], "person" => [] }.freeze
        # What a field may not be called: what the command layer and a form keep for themselves, what the CLI takes for its
        # own, and what a command of a package takes beside its fields. The columns of the records' table are kept too (COLUMNS).
        RESERVED = [ *%w[ quote gate reason prov source code clear limit after action controller format path ],
          *%w[ authenticity_token commit _method utf8 return_to ], *Cli::Arguments::OWN, *Cli::Arguments::SECRETS ].freeze

        # A control's name hides what its form has by the same name, so a field named after what a form is read by, here, in Turbo or in the
        # morph, would leave its page deaf. DeclarativePagesSystemTest asks the forms themselves what is read of them. What a form has and
        # nobody reads (`title`, `name`, `length`) is a word like another.
        OF_FORM = %w[ animate append attributes before blur children click closest contains dataset elements encoding enctype focus hidden id inert matches method
          normalize prepend remove reset submit target ].freeze

        TEXT_MAX = 500
        INTEGER_MAX = 999_999_999_999
        MAX_OPTIONS = 40
        LINK_MAX = 40
        # A person's slug (Person).
        PERSON_MAX = 48
        # Money is a decimal text, never a float: "42.50".
        MONEY = '\A-?(?:0|[1-9][0-9]{0,11})\.[0-9]{2}\z'.freeze

        # The format alone lets a space or a line break before the day.
        DATE = '\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z'.freeze

        # What Brain computes or records of each record: the columns of its table, which records_test compares. They are written here because a
        # package is read as Brain starts, and nothing of a start opens a database (config/puma.rb moves the files after it).
        COLUMNS = %w[ id extension record_type code schema_version document state created_at updated_at ].freeze

        def self.kept?(name) = RESERVED.include?(name) || COLUMNS.include?(name)

        attr_reader :name, :type, :required, :min, :max, :options, :to

        def initialize(name, declared, at:)
          @name = name
          refuse_at at, :field_reserved, value: name if self.class.kept?(name)
          mapping(declared, at, known: [ "type", "required", *TYPES.values.flatten.uniq ])
          refuse_outside at + [ "type" ], declared["type"], TYPES.keys unless TYPES.key?(declared["type"])

          Declarative.refuse(:package_field_of_form, file:, key: place(at)) if OF_FORM.include?(name)

          @type = declared["type"]
          mapping(declared, at, known: [ "type", "required", *TYPES.fetch(type) ])
          @required = declared.fetch("required", false)
          refuse_at at + [ "required" ], :yes_or_no unless required.in?([ true, false ])
          take_bounds(declared, at)
          @options = declared["options"]
          refuse_at at + [ "options" ], :options, max: MAX_OPTIONS if type == "choice" && !options?
          @to = declared["to"]
          refuse_at at + [ "to" ], :link_to, known: Declarative.listed(Links::CORE.keys) if type == "link" && !(to.is_a?(String) && Points::PREFIX.match?(to))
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

        # The same as a param of a command (Commands::Declaration), with what its form draws (Form::Definition).
        def param = { **typed, takes: method(:draws?) }

        # Whether its control can show a value and give it back as it is. A record keeps what the field took when it was written, and a
        # browser empties, or refuses, what the control of today's does not take; its calendar begins in the year 1.
        def draws?(value) = takes?(value) && (type != "date" || value >= "0001")

        def typed
          case type
          when "integer" then { type: :integer, min:, max: }
          when "money" then { type: :string, max:, input: :money }
          when "date" then { type: :date, input: :date }
          when "person" then { type: :string, max:, input: :combobox, source: :people }
          when "boolean" then { type: :boolean, input: :select, choices: [ *blank, *%w[ true false ].map { [ I18n.t("extension_records.template.#{it}"), it ] } ] }
          when "choice" then { type: :string, enum: options, choices: [ *blank, *options ] }
          when "link" then { type: :string, code: true, max: }
          else { type: :string, max: }
          end
        end
        private :typed

        # A value that fits, for the example the catalog shows.
        def sample
          case type
          when "integer" then 1.clamp(min, max)
          when "money" then "42.50"
          when "boolean" then true
          when "date" then "2026-12-01"
          when "choice" then options.first
          when "link" then ::Codes::WIDTHS.key?(to) ? ::Codes.make(to, 1) : "#{to}-0001"
          when "person" then "marina-demo"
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
          # A choice nobody has to make has none to begin with.
          def blank = required ? [] : [ [ "", "" ] ]

          # The document's own judge, for this one value; a link's kind is asked beside it, as when it is written.
          def takes?(value)
            (!value.is_a?(String) || value.valid_encoding?) && @judge.valid?(value) && (type != "link" || ::Codes.split(value)&.first == to)
          end

          def take_bounds(declared, at)
            low, high = type == "integer" ? [ -INTEGER_MAX, INTEGER_MAX ] : [ 1, Commands::Declaration::MAX_LENGTH ]
            @min = declared.fetch("min", (low if type == "integer"))
            @max = declared.fetch("max", { "text" => TEXT_MAX, "integer" => high, "person" => PERSON_MAX }.fetch(type, LINK_MAX))
            refuse_at at + [ "max" ], :number, min: low, max: high unless max.is_a?(Integer) && max.between?(low, high)
            refuse_at(at + [ "min" ], :number, min: low, max:) if type == "integer" && !(min.is_a?(Integer) && min.between?(low, max))
          end

          def options?
            options.is_a?(Array) && options.size.between?(1, MAX_OPTIONS) && options.uniq == options && options.all? { it.is_a?(String) && NAME.match?(it) }
          end

          def file = RecordType::FILE
      end
    end
  end
end
