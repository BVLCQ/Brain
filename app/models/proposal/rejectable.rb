# Rejecting says why, and is the owner's act (Brain 2's `proposal reject`, OWNER_ONLY): the reason is what keeps the
# same proposal from coming back without new evidence. Expiring withdraws a proposal nobody needs any more, with a
# reason, and is anyone's (`obsoleta`). Reopening, the owner's, is the inverse of both, and of the sweep: the proposal
# goes back to the queue. A proposal the owner accepted stays accepted: its effect is undone on the task.
module Proposal::Rejectable
  extend ActiveSupport::Concern

  included do
    acts :rejected, as: :owner_act, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
    acts :expired, as: :fact, opposite: :reopened, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
    acts :reopened, as: :owner_act, undo: ->(event, **provenance) { restore_before_reopen(event, **provenance) }
  end

  class_methods do
    # The events of the owner's that rejected closing this task, of the proposals still rejected.
    def closings_rejected(task)
      where(kind: "fechar-acao", target: task).select(&:rejected_by_owner?).filter_map { it.events.where(action: %w[ proposal_rejected v2_proposal_rejected ]).order(:id).last }
    end
  end

  def reject(reason:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:rejected, :owner_only)
    refuse_to(:rejected, :reason_required, field: :reason) if reason.blank?
    refuse_to(:rejected, :not_open, status:) unless pending?

    close_as :rejected, "rejeitada", reason:, prov:, source:, occurred_on:
  end

  def expire(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:expired, :reason_required, field: :reason) if reason.blank?
    refuse_to(:expired, :not_open, status:) unless pending?

    close_as :expired, "obsoleta", reason:, prov:, source:, occurred_on:
  end

  def reopen(reason:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:reopened, :owner_only)
    refuse_to(:reopened, :reason_required, field: :reason) if reason.blank?
    refuse_to(:reopened, :already_open) if pending?
    refuse_to(:reopened, :accepted_by_owner) if accepted? && events.order(:id).last&.action == "proposal_accepted"
    refuse_open_twin

    transaction do
      before = { status:, reason: self.reason }.compact
      update!(status: "aberta", reason: nil, closed_on: nil)
      track_event :reopened, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end

  # The inverse of a reopening: expired again when it had expired, else rejected again, with the reason it had. Expiring
  # is anyone's, but the reopening it takes back was the owner's, so it is his either way (#55).
  def restore_before_reopen(event, **provenance)
    require_owner_gate(:reopened, :owner_only)
    before = event.particulars.fetch("before")
    reason = before["reason"].presence || event.undo_reason

    before["status"] == "obsoleta" ? expire(reason:, **provenance) : reject(reason:, **provenance)
  end

  def rejected?
    status == "rejeitada"
  end

  # Rejected by him, and not by the sweep, which speaks for the system (Proposal::Sweepable).
  def rejected_by_owner?
    rejected? && events.where(action: %w[ proposal_rejected proposal_superseded ]).order(:id).last&.action != "proposal_superseded"
  end

  private
    def close_as(verb, status, reason:, prov:, source:, occurred_on:)
      transaction do
        update!(status:, reason:, closed_on: occurred_on || Current.today)
        track_event verb, particulars: { reason: }, prov:, source:, occurred_on:
      end
    end

    # A duplicate pair has one open proposal at a time.
    def refuse_open_twin
      if kind.in?(Proposal::DUPLICATE_KINDS) && target && into
        twin = self.class.pending.where(kind: Proposal::DUPLICATE_KINDS).where.not(id:).find_by(target: [ target, into ], into: [ target, into ])
        refuse_to(:reopened, :duplicate_proposed, kind:, target: target.code, into: into.code, other: twin.code) if twin
      end
    end
end
