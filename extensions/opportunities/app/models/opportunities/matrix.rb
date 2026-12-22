module Opportunities
  # Portfólio › Matriz (K-02; Brain 2's portfolio.quadrant and matrix): impact × ease, a score of 3 or more counting as
  # high, the highest ICE first in each quadrant. The closed ones and those not yet scored stay out. The rubric goes
  # beside it, from its one source.
  #
  # The screen is the owner's pick D of `matriz` ("Plano e ajuste lado a lado"): the 5 × 5 plane, each point an open
  # opportunity at its impact and ease, and beside it the chosen one's three scores, each read against its rubric. A
  # point is chosen by its code (`selected`); with none, the first open one whose ICE waits for the owner (suggested, or
  # not given yet), else the first open one.
  class Matrix
    QUADRANTS = [ "ganho rápido", "aposta", "preencher depois", "evitar" ].freeze
    # Each quadrant's locale key, in QUADRANTS' order.
    QUADRANT_KEYS = %w[ quick_win bet later avoid ].freeze
    HIGH = 3

    # The plane's corners carry their quadrant's name, as Brain 2's matrix does.
    CORNERS = { [ 5, 5 ] => "quick_win", [ 5, 1 ] => "bet", [ 1, 5 ] => "later", [ 1, 1 ] => "avoid" }.freeze

    Cell = Data.define(:impact, :ease, :quadrant, :corner, :opportunities)

    def initialize(selected: nil)
      @selected_code = Brain::Extensions.code(selected) if selected.present?
    end

    def quadrants
      placed = Opportunity.order(:code).to_a.select { Opportunity::CLOSED.exclude?(it.status) }.group_by { quadrant_of(it) }

      QUADRANTS.index_with { (placed[it] || []).sort_by { [ -it.score.to_i, it.code ] }.map(&:code) }
    end

    def rubric
      Opportunity::Rubric.to_h
    end

    # The plane, row by row: impact from 5 down to 1, and in each row ease from 1 to 5.
    def rows
      placed = open.select(&:score).group_by { [ it.impact, it.ease ] }
      levels = Opportunity::Rubric.levels

      levels.map do |impact|
        levels.reverse.map do |ease|
          Cell.new(impact:, ease:, quadrant: quadrant_key(impact, ease), corner: CORNERS[[ impact, ease ]],
            opportunities: (placed[[ impact, ease ]] || []).sort_by { [ -it.score, it.code ] })
        end
      end
    end

    def any?
      open.any?
    end

    # The open opportunities with no ICE yet, which the plane cannot place.
    def unscored
      open.reject(&:score)
    end

    def selected
      open.find { it.code == @selected_code } || open.find { it.ice_suggested || it.score.nil? } || open.first
    end

    # An opportunity's quadrant key (QUADRANT_KEYS), or nil while it has no ICE.
    def quadrant_key_of(opportunity)
      quadrant_key(opportunity.impact, opportunity.ease) if opportunity.score
    end

    # Brain 2's quadrant(o): the quadrant's name, or nil while impact or ease is missing — the score may still be.
    def quadrant_label_of(opportunity)
      quadrant(opportunity.impact, opportunity.ease) if opportunity.impact && opportunity.ease
    end

    private
      def open
        @open ||= Opportunity.where.not(status: Opportunity::CLOSED).order(:code).to_a
      end

      def quadrant_key(impact, ease)
        QUADRANT_KEYS[QUADRANTS.index(quadrant(impact, ease))]
      end

      def quadrant_of(opportunity)
        quadrant(opportunity.impact, opportunity.ease) if opportunity.impact && opportunity.ease
      end

      def quadrant(impact, ease)
        high_impact, high_ease = impact >= HIGH, ease >= HIGH

        if high_impact
          high_ease ? QUADRANTS[0] : QUADRANTS[1]
        else
          high_ease ? QUADRANTS[2] : QUADRANTS[3]
        end
      end
  end
end
