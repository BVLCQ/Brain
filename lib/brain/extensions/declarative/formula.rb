module Brain
  module Extensions
    module Declarative
      # A formula of a package, read into a tree and worked out by Brain alone (R1, ADR-0030 item 17). It knows numbers, texts,
      # dates, yes or no, and lists of them: there is no object in it, so nothing to call or to reach. The names it may use are
      # given with their types, and what each operation takes is judged as it is read, so a sound formula fails later only on
      # what a value brings (Failed).
      #
      #   Formula.new("IF(paes = 0, 0, total / paes)", names: { "paes" => :number, "total" => :number })
      #
      # Numbers are exact (Rational), so an answer is the same on every machine. An empty value makes a sum or a comparison of
      # order empty, is skipped by a function over many, and counts as a no in a condition.
      class Formula
        # What does not read, and where it stops.
        class Invalid < StandardError
          attr_reader :near

          def initialize(near)
            @near = near
            super("a formula stops at #{near.inspect}")
          end
        end

        # A sound formula whose values have no answer: `zero_division`, `too_large`, `too_long`, `too_many`, `unfit`.
        class Failed < StandardError
          attr_reader :reason

          def initialize(reason)
            @reason = reason
            super(reason.to_s)
          end
        end

        MAX_LENGTH = 2_000
        # Each node of the tree takes one token at least, so this is the bound of the tree too.
        MAX_TOKENS = 200
        MAX_DEPTH = 32
        # A node, or an item of a list, is a step.
        MAX_STEPS = 10_000
        # Of a numerator, and of a denominator.
        MAX_BITS = 256
        # Of a text on the way, and of an answer: a list answers many at once.
        MAX_TEXT = 1_000
        LITERAL_MAX = 200
        MAX_DIGITS = 6

        TOKEN = %r{\G(?:(?<space>[ \n]+)|(?<text>'[^']*')|(?<mark>!=|<=|>=|[-+*/%=<>(),])|(?<number>[0-9]{1,12}(?:\.[0-9]{1,6})?)|(?<name>[a-z][a-z0-9_]*)|(?<word>[A-Z]+))}
        # How tight each operator holds, the loosest first.
        LEVELS = [ %w[ = != < <= > >= ], %w[ + - ], %w[ * / % ] ].freeze
        CONSTANTS = { "TRUE" => true, "FALSE" => false }.freeze
        ORDERED = %i[ number date ].freeze

        Token = Data.define(:kind, :text, :at)
        Node = Data.define(:type, :op, :args)

        class << self
          # A number as a text, with that many places, half away from zero.
          def decimal(number, places)
            whole, rest = (number.abs * 10**places).round(half: :up).divmod(10**places)
            sign = "-" if number.negative? && (whole.positive? || rest.positive?)
            "#{sign}#{whole}#{".#{rest.to_s.rjust(places, "0")}" if places.positive?}"
          end
        end

        def initialize(text, names:)
          raise Invalid, "" unless text.is_a?(String) && text.length <= MAX_LENGTH

          @names = names
          @tokens = read(text)
          @depth = 0
          @tree = expression
          raise Invalid, text[@tokens.first.at..] if @tokens.any?
          freeze
        end

        def type = @tree.type

        # The answer, nil when it is empty. `values` gives the value of a name (a Rational, a String, a Date, true, false, nil, or
        # a list), asked only when the formula gets to it.
        def value(values, today:)
          Working.new(values, today).run(@tree)
        end

        private
          def read(text)
            tokens, at = [], 0
            while at < text.length
              match = TOKEN.match(text, at) || raise(Invalid, text[at..])

              kind = match.named_captures.compact.keys.first.to_sym
              raise Invalid, text[at..] if tokens.size == MAX_TOKENS || (kind == :text && !literal?(match[0][1..-2]))
              tokens << Token.new(kind:, text: match[0], at:) unless kind == :space
              at = match.end(0)
            end
            tokens
          end

          def literal?(text) = text.delete(" ").empty? ? text.length <= LITERAL_MAX : Declarative.line?(text, LITERAL_MAX)

          def expression(level = 0)
            return signed if level == LEVELS.size

            left = expression(level + 1)
            while @tokens.first&.kind == :mark && LEVELS[level].include?(@tokens.first.text)
              sign = @tokens.shift
              left = joined(sign, left, expression(level + 1))
            end
            left
          end

          def signed
            deeper do
              if @tokens.first&.text == "-"
                sign = @tokens.shift
                node(sign, :number, "negative", [ signed ], [ :number ])
              else
                term
              end
            end
          end

          def term
            token = @tokens.shift || raise(Invalid, "")

            case token.kind
            when :number then Node.new(:number, "literal", [ token.text.to_r ])
            when :text then Node.new(:text, "literal", [ (token.text[1..-2] unless token.text == "''") ])
            when :name then Node.new(@names.fetch(token.text) { raise Invalid, token.text }, "name", [ token.text ])
            when :word then CONSTANTS.key?(token.text) ? Node.new(:boolean, "literal", [ CONSTANTS[token.text] ]) : function(token)
            else
              raise Invalid, token.text unless token.text == "("
              expression.tap { take ")" }
            end
          end

          def function(token)
            take "("
            args = []
            until @tokens.first&.text == ")"
              take "," if args.any?
              args << expression
            end
            take ")"
            call(token, args)
          end

          def call(token, args)
            types = args.map(&:type)
            each = types.map { it.is_a?(Array) ? it.first : it }

            case token.text
            when "TODAY" then node(token, :date, "TODAY", args, [])
            when "NOT" then node(token, :boolean, "NOT", args, [ :boolean ])
            when "ABS" then node(token, :number, "ABS", args, [ :number ])
            when "AND", "OR" then node(token, :boolean, token.text, args, [ :boolean ] * [ args.size, 1 ].max)
            when "CONCAT" then node(token, :text, "CONCAT", args, [ :text ] * [ args.size, 1 ].max)
            when "IF" then node(token, types[1], "IF", args, [ :boolean, types[1], types[1] ])
            when "EMPTY" then node(token, :boolean, "EMPTY", args, types.first(1).presence || [ :boolean ])
            when "COUNT" then node(token, :number, "COUNT", args, types.presence || [ :number ])
            when "SUM", "AVG" then node(token, :number, token.text, args, (types if args.any? && each.all?(:number)))
            when "MIN", "MAX" then node(token, each.first, token.text, args, (types if each.uniq.one? && ORDERED.include?(each.first)))
            when "ROUND"
              digits = args.last&.args&.first if args.last&.op == "literal"
              raise Invalid, token.text unless digits.is_a?(Rational) && digits.denominator == 1 && digits <= MAX_DIGITS
              node(token, :number, "ROUND", args, [ :number, :number ])
            else raise Invalid, token.text
            end
          end

          def joined(sign, left, right)
            types = [ left.type, right.type ]
            same = left.type == right.type

            case sign.text
            when "=", "!=" then node(sign, :boolean, sign.text, [ left, right ], (types if same && !left.type.is_a?(Array)))
            when "<", "<=", ">", ">=" then node(sign, :boolean, sign.text, [ left, right ], (types if same && ORDERED.include?(left.type)))
            else
              days = sign.text == "-" && types == %i[ date date ]
              node(sign, :number, days ? "days" : sign.text, [ left, right ], days ? types : %i[ number number ])
            end
          end

          # What an operation is, once what it was given is what it takes.
          def node(token, type, op, args, wanted)
            raise Invalid, token.text unless args.map(&:type) == wanted

            Node.new(type, op, args.freeze)
          end

          def take(mark)
            raise Invalid, @tokens.first&.text.to_s unless @tokens.first&.text == mark
            @tokens.shift
          end

          def deeper
            raise Invalid, @tokens.first&.text.to_s if (@depth += 1) > MAX_DEPTH
            yield.tap { @depth -= 1 }
          end
      end
    end
  end
end
