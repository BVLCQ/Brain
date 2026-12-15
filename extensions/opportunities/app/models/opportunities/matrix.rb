module Opportunities
  # Portfólio › Matriz (K-02; Brain 2's portfolio.quadrant and matrix): impact × ease, a score of 3 or more counting as
  # high, the highest ICE first in each quadrant. The closed ones and those not yet scored stay out. The rubric goes
  # beside it, from its one source.
  class Matrix
    QUADRANTS = [ "ganho rápido", "aposta", "preencher depois", "evitar" ].freeze
    HIGH = 3

    def quadrants
      placed = Opportunity.order(:code).to_a.select { Opportunity::CLOSED.exclude?(it.status) }.group_by { quadrant_of(it) }

      QUADRANTS.index_with { (placed[it] || []).sort_by { [ -it.score.to_i, it.code ] }.map(&:code) }
    end

    def rubric
      Opportunity::Rubric.to_h
    end

    private
      def quadrant_of(opportunity)
        if opportunity.impact && opportunity.ease
          high_impact, high_ease = opportunity.impact >= HIGH, opportunity.ease >= HIGH

          if high_impact
            high_ease ? QUADRANTS[0] : QUADRANTS[1]
          else
            high_ease ? QUADRANTS[2] : QUADRANTS[3]
          end
        end
      end
  end
end
