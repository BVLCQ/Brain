module Brain
  module Extensions
    module Declarative
      # The values of a record by what the package says they are, and how each is written for the owner: the one way, in the file a
      # template makes and on the page. What a record kept and today's field would refuse is no value, as in a formula.
      module Typed
        # An option or a state: compared by its name, printed by its label, sorted by its place in the package.
        class Name < String
          attr_reader :label, :place

          def initialize(name, label, place)
            super(name)
            @label, @place = label, place
          end
        end

        private
          def field_value(field, kept, type)
            value = field.operand(kept)

            case field.type
            when "money" then value && BigDecimal(kept)
            when "choice" then value && Name.new(value, type.texts.dig("options", field.name, value), field.options.index(value))
            else value
            end
          rescue Formula::Failed
            nil
          end

          def computed_value(type, answer)
            case type
            when "number" then answer&.to_r
            when "money" then answer && BigDecimal(answer)
            when "date" then answer && Date.iso8601(answer)
            else answer
            end
          end

          def told(value)
            case value
            when Name then value.label
            when BigDecimal then number(Formula.decimal(value.to_r, 2))
            when Numeric then number(Formula.decimal(value.to_r, Computed::PLACES).sub(/\.?0+\z/, ""))
            when Date then value.strftime("%d/%m/%Y")
            when true, false then I18n.t("extension_records.template.#{value}")
            else value.to_s
            end
          end

          def number(text) = ActiveSupport::NumberHelper.number_to_delimited(text, delimiter: ".", separator: ",")
      end
    end
  end
end
