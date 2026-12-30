module Brain
  module Extensions
    module Declarative
      # The state machine of a type of record (`states` and `moves` of `records.yml`, ADR-0030 item 16): its states, the first of
      # them where a record starts, and the moves between them, the only way from one to another. A move with a gate is the
      # owner's, in person or relayed with his words; one with none is a fact, which an agent may record.
      class Moves
        include Part

        MAX_STATES = 20
        MAX_MOVES = 40
        # What a move may ask: that the owner makes it (`owner`), or that he makes it and says why (`reason`).
        GATES = %w[ owner reason ].freeze

        Move = Data.define(:name, :from, :to, :gate) do
          def his? = !gate.nil?
          def reasoned? = gate == "reason"
        end

        attr_reader :states

        # Nil for a type with neither: its records have no state.
        def self.read(declared, at:)
          new(declared, at:) if declared.key?("states") || declared.key?("moves")
        end

        def initialize(declared, at:)
          @states = declared["states"]
          refuse_at at + [ "states" ], :states, max: MAX_STATES unless states.is_a?(Array) && states.size.between?(2, MAX_STATES) && states.uniq == states && states.all? { it.is_a?(String) && NAME.match?(it) }

          @moves = named(declared["moves"], at + [ "moves" ], max: MAX_MOVES).to_h { |name, spec| [ name, move(name, spec, at + [ "moves", name ]) ] }.freeze
          freeze
        end

        def start = states.first
        def names = @moves.keys
        def all = @moves.values
        def [](name) = @moves[name]
        # Whether no move leaves it: what is there is done with.
        def ended?(state) = @moves.values.none? { it.from.include?(state) }
        def between(from, to) = @moves.values.find { it.from.include?(from) && it.to == to }

        private
          # No two moves go from one state to the same other: the one with no gate would be the way around the other's.
          def move(name, declared, at)
            from, to, gate = mapping(declared, at, known: %w[ from to gate ]).values_at("from", "to", "gate")
            refuse_outside at + [ "to" ], to, states unless states.include?(to)
            refuse_at at + [ "from" ], :move_from, known: Declarative.listed(states - [ to ]) unless from.is_a?(Array) && from.any? && from.uniq == from && (from - states).empty? && from.exclude?(to)
            refuse_outside at + [ "gate" ], gate, GATES if declared.key?("gate") && GATES.exclude?(gate)
            refuse_at at + [ "from" ], :move_twice if (@ways ||= Set.new).intersect?(ways = from.product([ to ]))

            @ways.merge(ways)
            Move.new(name:, from: from.freeze, to:, gate:)
          end

          def file = RecordType::FILE
      end
    end
  end
end
