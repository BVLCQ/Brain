# What an agent says for a proposal, and what it adds while the proposal waits (#70, D-11). An agent asks one thing of a kind
# about a task at a time: asking again finds the open proposal, and what it says anew is added there, so the owner reads one
# item and not one for each round. Each text is kept in its event, which is what tells a new reason from an old one.
module Proposal::Evidenced
  extend ActiveSupport::Concern

  # Past this it waits for the owner as it is.
  EVIDENCE_MAX = 6_000

  included do
    acts :evidenced, as: :fact, undo: ->(event, **provenance) { write_evidence(event.particulars.dig("before", "evidence"), **provenance) }
  end

  class_methods do
    # What an agent alone or an unattended run proposes: the proposal, and whether this call opened it (`:proposed`), added
    # evidence to the open one (`:added`), or said nothing new (`:standing`).
    def ask(kind:, summary: nil, target: nil, into: nil, evidence: nil, event: nil, field: nil, value: nil, **provenance)
      raise refusal(:opened, :summary_required, field: :summary) if summary.blank? && kind != "mudar-decisao"

      transaction do
        if (open = standing(kind:, summary:, target:, into:, change: (Proposal::Change.asked(event:, field:, value:) if kind == "mudar-decisao")))
          said = [ summary, evidence ].compact_blank.reject { open.told?(it) }
          open.write_evidence([ open.evidence.presence, *said ].compact.join(" · "), said:, **provenance) if said.any?
          [ open, said.any? ? :added : :standing ]
        else
          [ propose(kind:, summary:, target:, into:, evidence:, event:, field:, value:, **provenance), :proposed ]
        end
      end
    end

    private
      # Two updates of one task may be two matters (a title, an owner), so only the summary says whether they are one, as for
      # what is not about a task.
      def told_apart_by_summary?(kind)
        kind == "atualizar-acao" || Proposal::TASK_KINDS.exclude?(kind)
      end

      # The open proposal of this kind about the same task, or, where the summary tells them apart, the one in the same words;
      # for a change to what he decided, the one that asks this very change.
      def standing(kind:, summary:, target:, into:, change: nil)
        return pending.where(kind:).order(:id).find { it.change == change } if change

        about = [ target, into ].map { Codes.parse(it) || it.to_s.strip.presence }

        pending.where(kind:).includes(:target, :into).order(:id).find do
          [ it.target&.code || it.target_code, it.into&.code ] == about && (!told_apart_by_summary?(kind) || Folding.same_words?(it.summary, summary))
        end
      end
  end

  # Whether it already gave the owner this reason; no reason at all is nothing new.
  def told?(text)
    text.blank? || reasons.any? { Folding.same_words?(it, text) }
  end

  def write_evidence(text, said: [], prov: nil, source: nil, occurred_on: nil)
    refuse_to(:evidenced, :not_open, status:) unless pending?
    refuse_to(:evidenced, :evidence_full, field: :evidence, max: EVIDENCE_MAX) if text.to_s.length > EVIDENCE_MAX

    transaction do
      before = evidence
      update!(evidence: text)
      track_event :evidenced, particulars: { before: { evidence: before }, after: { evidence: text }, said: }.compact_blank, prov:, source:, occurred_on:
    end
  end

  private
    def reasons
      # What was taken back by an undo may be said again.
      kept = events.where(action: %w[ proposal_opened proposal_evidenced ]).reject(&:undone?).map(&:particulars)
      [ summary, evidence, *kept.flat_map { [ it.dig("after", "evidence"), *it["said"] ] } ].compact_blank
    end
end
