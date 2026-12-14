# Dropping (Brain 2's `action drop`) always says why. Its inverse is reopening.
module Task::Droppable
  extend ActiveSupport::Concern

  included do
    owner_acts :dropped
  end

  def drop(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:dropped, :reason_required, field: :reason) if reason.blank?
    refuse_to(:dropped, :not_open, status:) unless open?

    transaction do
      before = status
      update!(status: "descartada", drop_reason: reason)
      track_event :dropped, particulars: { reason:, before: { status: before } }, prov:, source:, occurred_on:
    end
  end

  def dropped?
    status == "descartada"
  end
end
