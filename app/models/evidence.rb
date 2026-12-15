# A hard signal (D-01, G-07; ADR-0003): what lets an agent or an Auto-sync run make an autonomous change alone. The
# list is closed: a tracker card in a done status, a merged PR or a commit on the default branch, a meeting that
# already happened, and the owner's own statement. Anything else is a guess, which becomes a proposal or a question.
#
# The tracker card and the meeting are read from an original (the snapshot, the transcript or notes); a merged PR from
# an original or from local git, named in the details; the owner's statement is his quote, typed in the UI or relayed
# by an agent. A recorded signal never changes.
class Evidence < ApplicationRecord
  include Eventable, Refusable

  KINDS = %w[ tracker_done pr_merged meeting_happened owner_said ].freeze
  # The details that name a merged PR or a commit when no original holds it.
  GIT_DETAILS = %w[ pr commit ].freeze

  acts :recorded, as: :fact

  belongs_to :original, optional: true

  attr_readonly :kind, :original_id, :quote, :details

  validates :kind, inclusion: { in: KINDS }

  class << self
    # The original is a record or any form of its code. The owner's statement comes from the owner's voice only (in
    # person, or relayed with his quote, which it defaults to).
    def record(kind:, original: nil, quote: nil, details: {}, prov: nil, source: nil, occurred_on: nil)
      kind = kind.to_s
      original = Original.find_by_code!(original) if original.present? && !original.is_a?(Original)
      quote = quote.presence || Current.quote if kind == "owner_said"
      refuse_ungrounded(kind, original, quote, details)

      transaction do
        evidence = create!(kind:, original:, quote:, details:)
        evidence.track_event :recorded, prov:, source: source || original&.code, occurred_on:, particulars: evidence.state
        evidence
      end
    end

    private
      def refuse_ungrounded(kind, original, quote, details)
        if KINDS.exclude?(kind)
          raise refusal(:recorded, :kind_invalid, field: :kind, value: kind, kinds: KINDS.join(", "))
        elsif !details.is_a?(Hash)
          raise refusal(:recorded, :details_invalid, field: :details)
        elsif kind == "owner_said"
          Autonomy::Policy.authorize("owner_act", action: "evidence_recorded")
          raise refusal(:recorded, :quote_required, field: :quote) if quote.blank?
        elsif original.nil? && (kind != "pr_merged" || !git_ref?(details))
          raise refusal(:recorded, kind == "pr_merged" ? :git_ref_required : :original_required, field: :original)
        end
      end

      def git_ref?(details)
        details.stringify_keys.values_at(*GIT_DETAILS).any?(&:present?)
      end
  end

  # What the event records of the signal.
  def state
    { kind:, original: original&.code, quote:, details: }.compact_blank
  end
end
