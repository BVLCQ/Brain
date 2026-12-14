# Reopening a closed or dropped task (Brain 2's `action reopen`) always says why, and forgets the closure, the drop
# reason and the task it duplicated: the history keeps them.
module Task::Reopenable
  extend ActiveSupport::Concern

  included do
    owner_acts :reopened
  end

  def reopen(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:reopened, :reason_required, field: :reason) if reason.blank?
    refuse_to(:reopened, :already_open) if open?

    transaction do
      before = { status:, duplicate_of: duplicate_of&.code }.compact
      closure&.destroy!
      association(:closure).reset
      update!(status: "aberta", drop_reason: nil, duplicate_of: nil)
      track_event :reopened, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end
end
