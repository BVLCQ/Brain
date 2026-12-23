module Opportunities
  # ICE: impact, confidence and ease, each a whole number from 1 to 5 (Rubric::RANGE), and their product, the score
  # (1–125), computed, never taken as input. An agent's or an unattended run's rating is a suggestion, shown in pink with
  # its reason until the owner confirms it; the owner's, in person or relayed, is confirmed (Brain 2's
  # `opportunity score` and state._score). The rubric says what each score means; it guides, the model validates.
  module Opportunity::Rateable
    extend ActiveSupport::Concern

    def score
      if impact && confidence && ease
        impact * confidence * ease
      end
    end

    # Its inverse is rating again with the `before` it records.
    def rate(impact:, confidence:, ease:, reason: nil, prov: nil, source: nil, occurred_on: nil)
      scores = { impact:, confidence:, ease: }.to_h { |axis, value| [ axis, axis_score(axis, value) ] }
      suggested = agent_voice?
      refuse_over_confirmed(scores) if suggested && confirmed_rating?(rating)

      transaction do
        before = rating
        update!(**scores, ice_suggested: suggested, ice_reason: (reason.to_s.strip.presence if suggested))
        track_event :scored, prov:, source:, occurred_on:, particulars: { before: before.compact.presence, after: rating.compact }.compact
      end
    end

    # The owner takes the suggested scores as they are.
    def confirm_ice(occurred_on: nil)
      require_owner_gate(:scored, :ice_gate)
      refuse_to(:scored, :nothing_suggested) unless score && ice_suggested

      rate(impact:, confidence:, ease:, occurred_on:)
    end

    private
      # The score he confirmed stands (D-11), unless he said yes to these very ones since. #61 shows an agent's new one beside
      # it; until then it is refused.
      def refuse_over_confirmed(scores)
        sentence = I18n.t("opportunities.score_sentence", code:, **scores)
        his = owner_events("opportunity_scored", "v2_opportunity_scored").last&.id.to_i
        refuse_over_owner(:scored, :score_is_his, sentence:) unless self.class.owner_agreed?(sentence, since: his)
      end

      def rating
        { impact:, confidence:, ease:, suggested: (ice_suggested if score), reason: ice_reason }
      end

      # A whole rating nobody marked as a suggestion: the owner's.
      def confirmed_rating?(rating)
        rating.values_at(:impact, :confidence, :ease).all? && !rating[:suggested]
      end

      def axis_score(axis, value)
        number = value.is_a?(Integer) ? value : (Integer(value, 10) if value.is_a?(String) && value.strip.match?(/\A[0-9]+\z/))
        number&.in?(Opportunity::Rubric::RANGE) ? number : refuse_to(:scored, :ice_invalid, field: axis, axis:, value: value.inspect)
      end
  end
end
