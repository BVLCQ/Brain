module Brain
  module Extensions
    module Declarative
      # One working out of a tree, with its steps counted.
      class Formula::Working
        def initialize(values, today)
          @values, @today, @steps = values, today, 0
        end

        def run(tree)
          answer(tree).tap { text(it) if it.is_a?(String) }
        end

        private
          def answer(node)
            step
            args = node.args

            case node.op
            when "literal" then args.first
            when "name" then named(args.first)
            when "TODAY" then @today
            when "IF" then answer(args[0]) ? answer(args[1]) : answer(args[2])
            when "AND" then args.all? { answer(it) }
            when "OR" then args.any? { answer(it) }
            when "NOT" then !answer(args[0])
            when "EMPTY" then none?(answer(args[0]))
            when "=" then answer(args[0]) == answer(args[1])
            when "!=" then answer(args[0]) != answer(args[1])
            when "CONCAT" then text(args.map { answer(it) }.join).presence
            when "COUNT", "SUM", "AVG", "MIN", "MAX" then over(node.op, args.flat_map { answer(it) }.compact)
            else worked(node.op, args.map { answer(it) })
            end
          end

          def named(name)
            value = @values.call(name)
            value.each { step } if value.is_a?(Array)
            value
          end

          def none?(value) = value.nil? || (value.is_a?(Array) && value.compact.empty?)

          def over(op, items)
            case op
            when "COUNT" then items.size.to_r
            when "MIN" then items.min
            when "MAX" then items.max
            when "SUM" then sum(items)
            else number(sum(items) / items.size) if items.any?
            end
          end

          def sum(items) = items.reduce(0r) { |total, item| number(total + item) }

          # An operation on values that are all there; with one that is not, there is no answer.
          def worked(op, values)
            return if values.any?(&:nil?)

            one, other = values
            case op
            when "<", "<=", ">", ">=" then one.public_send(op, other)
            when "+", "-", "*" then number(one.public_send(op, other))
            when "/", "%"
              raise Formula::Failed, :zero_division if other.zero?
              number(op == "/" ? one / other : one % other)
            when "days" then (one - other).to_r
            when "negative" then -one
            when "ABS" then one.abs
            when "ROUND" then (one * 10**other.to_i).round(half: :up).to_r / 10**other.to_i
            end
          end

          def number(value)
            raise Formula::Failed, :too_large if [ value.numerator, value.denominator ].any? { it.bit_length > Formula::MAX_BITS }
            value
          end

          def text(value)
            raise Formula::Failed, :too_long if value.length > Formula::MAX_TEXT
            value
          end

          def step
            raise Formula::Failed, :too_many if (@steps += 1) > Formula::MAX_STEPS
          end
      end
    end
  end
end
