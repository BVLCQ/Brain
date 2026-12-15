# Dropping (Brain 2's `action drop`) always says why, and may name the task this one duplicates. Its inverse is
# reopening.
module Task::Droppable
  extend ActiveSupport::Concern

  included do
    acts :dropped, as: :owner_act, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }
  end

  def drop(reason:, duplicate_of: nil, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:dropped, :reason_required, field: :reason) if reason.blank?
    refuse_to(:dropped, :not_open, status:) unless open?
    duplicate_of = self.class.find_task(duplicate_of) if duplicate_of

    transaction do
      before = status
      update!(status: "descartada", drop_reason: reason, duplicate_of:)
      track_event :dropped, particulars: { reason:, duplicate_of: duplicate_of&.code, before: { status: before } }.compact,
        prov:, source:, occurred_on:
    end
  end

  def dropped?
    status == "descartada"
  end
end
