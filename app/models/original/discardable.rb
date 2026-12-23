# An original leaves the inbox without an artifact only discarded, and always says why (spec/07 §2). Its inverse is
# returning it to the inbox.
module Original::Discardable
  extend ActiveSupport::Concern

  included do
    acts :discarded, as: :fact, opposite: :returned, about: ->(it) { it.dig("before", "status") || "descartado" }, undo: ->(_event, **provenance) { return_to_inbox(**provenance) }

    validates :discard_reason, presence: true, if: :discarded?
  end

  def discard(reason:, prov: nil, source: nil, occurred_on: nil, particulars: {})
    refuse_to(:discarded, :reason_required, field: :reason) if reason.blank?
    refuse_to(:discarded, :not_in_inbox, status:) unless inbox?

    transaction do
      update!(status: "descartado", discard_reason: reason)
      track_event :discarded, particulars: { reason: }.merge(particulars), prov:, source:, occurred_on:
    end
  end

  def discarded?
    status == "descartado"
  end

  # The event that took it out of the inbox, whose undo brings it back.
  def discarding_event
    events.where(action: "original_discarded").order(:id).last if discarded?
  end
end
