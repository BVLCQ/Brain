# Reopening a closed or dropped task (Brain 2's `action reopen`) always says why, and forgets the closure, the drop
# reason and the task it duplicated: its event keeps them, as the before its undo restores.
#
# He reopens a task to `aberta`. The undo of a close, a drop or a merge gives back the status the task had (`as:`): one he
# was doing is one he is doing.
module Task::Reopenable
  extend ActiveSupport::Concern

  included do
    acts :reopened, as: :owner_act, undo: ->(event, **provenance) { restore_before_reopen(event, **provenance) }
  end

  def reopen(reason:, as: "aberta", prov: nil, source: nil, occurred_on: nil)
    refuse_to(:reopened, :reason_required, field: :reason) if reason.blank?
    refuse_to(:reopened, :already_open) if open?

    transaction do
      before = { status:, duplicate_of: duplicate_of&.code, reason: drop_reason, how: closure&.how, outcome: closure&.outcome,
        closed_on: closure&.closed_on }.compact
      closure&.destroy!
      association(:closure).reset
      update!(status: as, drop_reason: nil, duplicate_of: nil)
      track_event :reopened, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end

  # The open status the close or the drop of this event took it out of; an imported event may not say.
  def status_before(event)
    event&.particulars&.dig("before", "status").presence_in(Task::OPEN_STATUSES) || "aberta"
  end

  # The inverse of a reopening: closed again as it was, or dropped again with its reason, from what the reopening
  # recorded.
  def restore_before_reopen(event, prov: nil, source: nil, occurred_on: nil)
    before = event.particulars.fetch("before")

    if before["status"] == "fechada"
      close(how: before["how"], outcome: before["outcome"], prov:, source:, occurred_on: occurred_on || before["closed_on"]&.to_date)
    else
      drop(reason: before["reason"] || event.undo_reason, duplicate_of: before["duplicate_of"], prov:, source:, occurred_on:)
    end
  end
end
