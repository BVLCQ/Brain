# "Depois": put off on purpose. A parked task leaves the focus and "esta semana", and is never late. Parking is the
# owner's decision alone (Brain 2's schema: `parked` only by the owner).
module Task::Parkable
  extend ActiveSupport::Concern

  included do
    acts :parked, as: :owner_act, undo: ->(_event, **provenance) { unpark(**provenance) }
    acts :unparked, as: :owner_act, undo: ->(_event, **provenance) { park(**provenance) }

    scope :parked, -> { active.where(parked: true) }
  end

  def park(prov: nil, source: nil, occurred_on: nil)
    require_owner_voice(:parked, :park_owner_only)
    refuse_to(:parked, :not_open, status:) unless open?
    refuse_to(:parked, :already_parked) if parked?

    transaction do
      update!(parked: true)
      track_event :parked, prov:, source:, occurred_on:
    end
  end

  def unpark(prov: nil, source: nil, occurred_on: nil)
    require_owner_voice(:unparked, :park_owner_only)
    refuse_to(:unparked, :not_parked) unless parked?

    transaction do
      update!(parked: false)
      track_event :unparked, prov:, source:, occurred_on:
    end
  end

  def parked?
    open? && super
  end
end
