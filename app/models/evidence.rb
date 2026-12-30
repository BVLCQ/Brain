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
  # The params a command takes to name the hard signal its change rests on (P4-09): the kind, the original it was read
  # from, the owner's words, and the card, PR or commit it names. An agent's, never a field of the owner's forms.
  PARAMS = {
    signal: { type: :string, enum: KINDS, input: :none },
    signal_original: { type: :string, code: true, max: 100, input: :none },
    signal_quote: { type: :string, max: 2_000, input: :none },
    signal_card: { type: :string, code: true, max: 200, input: :none },
    signal_pr: { type: :string, max: 200, input: :none },
    signal_commit: { type: :string, code: true, max: 200, input: :none }
  }.freeze
  # What each of those details is called in the signal's details.
  DETAIL_PARAMS = { "signal_card" => "card", "signal_pr" => "pr", "signal_commit" => "commit" }.freeze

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

    # The signal a command's params name (PARAMS), as #record takes it, or nil when they name none. What only a signal
    # says, given with no kind, is refused rather than dropped.
    #
    # A merged PR or a commit named only in the details is local git Brain reads itself (G-04); an agent or an Auto-sync
    # run names the snapshot it saved of it (G-02), so what it read is there to check, never its word alone.
    def signal_in(params)
      params = params.to_h.stringify_keys
      details = DETAIL_PARAMS.to_h { |param, detail| [ detail, params[param].to_s.strip ] }.compact_blank

      if params["signal"].present?
        refuse_unsaved_git(params)
        { kind: params["signal"], original: params["signal_original"].presence, quote: params["signal_quote"].presence, details: }
      elsif details.any? || params["signal_original"].present? || params["signal_quote"].present?
        raise refusal(:recorded, :kind_required, field: :signal, kinds: KINDS.join(", "))
      end
    end

    # Records the signal, when there is one, and the change it allows, in one transaction: a refused change leaves no
    # signal behind, and a refused signal no change.
    def recording(signal, prov: nil, source: nil)
      transaction { yield(signal && record(**signal, prov:, source:)) }
    end

    private
      def refuse_unsaved_git(params)
        if params["signal"] == "pr_merged" && params["signal_original"].blank? && Current.agent_voice?
          raise refusal(:recorded, :snapshot_required, field: :signal_original)
        end
      end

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

  # Where the signal is, as a record cites it: the original's code, or the PR, commit or card its details name.
  def reference
    original&.code || details.stringify_keys.values_at(*GIT_DETAILS, "card").map { it.to_s.squish }.compact_blank.first
  end
end
