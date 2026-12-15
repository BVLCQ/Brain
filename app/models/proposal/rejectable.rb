# Rejecting says why, and is the owner's act (Brain 2's `proposal reject`, OWNER_ONLY): the reason is what keeps the
# same proposal from coming back without new evidence. Expiring withdraws a proposal nobody needs any more, with a
# reason, and is anyone's (`obsoleta`). Reopening, the owner's, is the inverse of both, and of the sweep: the proposal
# goes back to the queue. A proposal the owner accepted stays accepted: its effect is undone on the task.
module Proposal::Rejectable
  extend ActiveSupport::Concern

  included do
    owner_acts :rejected, :reopened
  end

  def reject(reason:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:rejected, :owner_only)
    refuse_to(:rejected, :reason_required, field: :reason) if reason.blank?
    refuse_to(:rejected, :not_open, status:) unless pending?

    close_as("rejeitada", :rejected, reason:, prov:, source:, occurred_on:)
  end

  def expire(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:expired, :reason_required, field: :reason) if reason.blank?
    refuse_to(:expired, :not_open, status:) unless pending?

    close_as("obsoleta", :expired, reason:, prov:, source:, occurred_on:)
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

  def rejected?
    status == "rejeitada"
  end

  private
    def close_as(status, verb, reason:, prov:, source:, occurred_on:)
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
