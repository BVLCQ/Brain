module Brain
  module Extensions
    module Declarative
      # A value Brain works out of a record each time it is read (`computed` of `records.yml`, ADR-0030 item 17): a formula over
      # the record's fields and its state, of a type the package says. It is no field, so nothing takes it as input and nothing
      # keeps it.
      class Computed
        include Part

        # What a formula of each type has to answer.
        TYPES = { "number" => :number, "money" => :number, "boolean" => :boolean, "date" => :date, "text" => :text }.freeze
        MAX_COMPUTED = 20
        # The places of a number that does not end sooner.
        PLACES = 6

        attr_reader :name, :type

        # `names` are the types of what the formula may name (Formula).
        def initialize(name, declared, at:, names:)
          @name = name
          @type, text = mapping(declared, at, known: %w[ type formula ]).values_at("type", "formula")
          refuse_outside at + [ "type" ], type, TYPES.keys unless TYPES.key?(type)

          @formula = Formula.new(text, names:)
          refuse_at at + [ "type" ], :formula_type, given: Formula.word(@formula.type), type:, known: TYPES.select { |_, answer| answer == @formula.type }.keys.join(", ") unless @formula.type == TYPES.fetch(type)
          freeze
        rescue Formula::Invalid => invalid
          Declarative.refuse(:package_formula, file:, key: place(at), near: Declarative.quote(invalid.near).presence || "…", why: Declarative.why(invalid.why, **invalid.values))
        end

        # As an answer has it: a number and money are decimal texts, as money is in a document. Nil when it is empty.
        def value(values, today:)
          answer = @formula.value(values, today:)

          case answer
          when Rational then type == "money" ? money(answer) : Formula.decimal(answer, PLACES).sub(/\.?0+\z/, "")
          when Date then answer.iso8601
          else answer
          end
        end

        private
          def money(answer)
            Formula.decimal(answer, 2).tap { |text| raise Formula::Failed, :too_large unless text.match?(Field::MONEY) }
          end

          def file = RecordType::FILE
      end
    end
  end
end
