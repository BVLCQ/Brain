# Dropping (Brain 2's `action drop`) always says why, and may name the task this one duplicates. Its inverse is
# reopening. A duplicate an agent merges on the decider's yes is dropped with the verdict (Task::Duplicable, G-08).
module Task::Droppable
  extend ActiveSupport::Concern

  included do
    acts :dropped, as: :owner_act, decided: true, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, as: status_before(event), **provenance) }
  end

  def drop(reason:, duplicate_of: nil, prov: nil, source: nil, occurred_on: nil, verdict: nil)
    raise ArgumentError, "task_dropped: a verdict backs only a duplicate's drop" if verdict && duplicate_of.nil?
    refuse_to(:dropped, :reason_required, field: :reason) if reason.blank?
    refuse_to(:dropped, :not_open, status:) unless open?
    duplicate_of = self.class.find_task(duplicate_of) if duplicate_of

    transaction do
      before = status
      update!(status: "descartada", drop_reason: reason, duplicate_of:)
      track_event :dropped, particulars: { reason:, duplicate_of: duplicate_of&.code, before: { status: before } }.compact,
        prov:, source:, occurred_on:, verdict:
    end
  end

  def dropped?
    status == "descartada"
  end
end
