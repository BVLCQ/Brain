module Brain
  module Extensions
    module Declarative
      class Template
        # The records as a template has them: plain values, by name, and never a model. What a record kept and today's field
        # would refuse is no value, as in a formula. What the template prints is written here, and kept beside the text with only
        # its mark in it, so nothing a value says is read as a line or a cell of the template.
        class Values
          # A code, which the document writes among its sources alone.
          class Code < String
            attr_reader :title

            def initialize(code, title)
              super(code)
              @title = title.to_s
            end
          end

          # An option or a state: compared by its name, printed by its label, sorted by its place in the package.
          class Name < String
            attr_reader :label, :place

            def initialize(name, label, place)
              super(name)
              @label, @place = label, place
            end
          end

          # Characters no template may have (Grammar).
          MARK = /\u0001([0-9]+)\u0002/

          def initialize(limits)
            @limits = limits
            @placed = []
            @codes = {}
          end

          def records(type)
            rows = ::ExtensionRecord.of(type).order(:id)
            @limits.read(rows)
            rows.map { record(it, type) }
          end

          # Liquid's `global_filter`: every value on its way to the text.
          def place(value)
            return if value.nil?

            text = told(value)
            @limits.write(text)
            @placed << text
            "\u0001#{@placed.size - 1}\u0002"
          end

          # The text of a part, its values in it, as the document cleans it: every line break is one, and nothing hidden parts a
          # code. There a code gives way to its record's title (Export::Prose), wherever it came from, so the title counts for each.
          def fill(text)
            ::AgentText::Cleaning.text(text.gsub(MARK) { @placed[$1.to_i] }).tap do |filled|
              filled.scan(codes) { |code| @limits.write(@codes[::Codes.parse(code)]&.title.to_s) }
            end
          end

          # The records whose code the template printed.
          def sources = @codes.values.map { Exports.source(it.to_s, it.title) }

          private
            def codes = @pattern ||= ::Export::Prose.codes

            def record(row, type)
              @limits.in_time
              answers, = type.compute(row.document, row.current_state)

              { "code" => Code.new(row.code, row.title), **type.fields.to_h { |name, field| [ name, field_value(field, row.document[name], type) ] },
                "state" => (state(row.current_state, type) if type.moves), **type.computed.to_h { |name, computed| [ name, computed_value(computed.type, answers[name]) ] } }
            end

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

            def state(name, type)
              Name.new(name, type.state_label(name), type.moves.states.index(name) || type.moves.states.size)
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
              when Code then (@codes[value.to_s] ||= value).to_s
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
end
