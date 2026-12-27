module Brain
  module Extensions
    module Declarative
      class Screens
        # The board: a column for each state, in the package's order, and one more for the records whose state the package has no
        # more, which stay in sight and which no move leaves. Each column counts all of its records and draws the first of them, as
        # many as fit in its share of the page, so the page is bounded however many there are (Q-56).
        class Board
          PER_COLUMN = 50
          MAX_CARDS = 250
          COLUMN_BYTES = 256.kilobytes

          # `place` is what the page knows a column by: a number, never a word of the package's.
          Column = Data.define(:place, :label, :count, :cards) do
            def more = count - cards.size
          end

          attr_reader :screens

          delegate :type, :create, to: :screens

          def initialize(screens)
            @screens = screens
          end

          def columns
            @columns ||= [ *type.moves.states.map.with_index { |state, place| column(state, place) }, *dropped ].then do |columns|
              there = Links.standing(columns.flat_map(&:cards).flat_map { it.linked.values })
              columns.map { |column| column.with(cards: column.cards.map { Card.new(it, screens, there:) }) }
            end
          end

          def empty? = counts.values.sum.zero?

          private
            # One written before its type had states is in the first (ExtensionRecord#current_state).
            def counts
              @counts ||= records.group(:state).count.each_with_object(Hash.new(0)) { |(state, count), counts| counts[state || type.moves.start] += count }
            end

            def records = ::ExtensionRecord.of(type)

            def column(state, place)
              kept = state == type.moves.start ? [ state, nil ] : state
              Column.new(place:, label: type.state_label(state), count: counts[state], cards: first(records.where(state: kept), ended: type.moves.ended?(state)))
            end

            def dropped
              left = counts.except(*type.moves.states)
              Column.new(place: type.moves.states.size, label: nil, count: left.values.sum, cards: first(records.where(state: left.keys), ended: false)) if left.any?
            end

            # In the order of the date the package names, those with none at the end; where nothing is left to do, the newest first.
            def first(records, ended:)
              if (order = screens.order)
                date = Arel::Nodes::NamedFunction.new("json_extract", [ ::ExtensionRecord.arel_table[:document], Arel::Nodes.build_quoted("$.#{order}") ])
                records = records.order(ended ? date.desc.nulls_last : date.asc.nulls_last)
              end
              records.order(id: ended ? :desc : :asc).limit(limit).within(COLUMN_BYTES).to_a
            end

            def limit = [ PER_COLUMN, MAX_CARDS / (type.moves.states.size + 1) ].min
        end
      end
    end
  end
end
