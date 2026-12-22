# Due dates (G-09). A due is firm, or the agent's suggestion with the reason it rests on, purple until the owner
# confirms it. Any due the owner gives is firm. Every change records the due before and after, and `restore_due`
# brings back the one an event replaced: the inverse of each of them. Restoring takes a firm due away or makes one firm
# with no confirmation asked, so it takes the owner's voice when either side is firm (#55, ADR-0003); an agent alone
# undoes only a change between suggestions.
module Task::Dueable
  extend ActiveSupport::Concern

  DUE_ACTIONS = %w[ task_due_set task_due_suggested task_due_confirmed task_due_cleared task_due_restored ].freeze

  included do
    acts :due_set, :due_suggested, :due_cleared, :due_restored, as: :fact, undo: ->(event, **provenance) { restore_due(event, **provenance) }
    acts :due_confirmed, as: :owner_act, undo: ->(event, **provenance) { restore_due(event, **provenance) }

    validates :due_on, :due_reason, presence: true, if: :due_suggested?
    validates :due_reason, absence: true, unless: :due_suggested?, on: :create

    scope :late, -> { active.where(parked: false, due_on: ...Current.today) }
    scope :due_within, ->(days) { active.where(parked: false, due_on: Current.today..(Current.today + days)) }
  end

  def set_due(on, **provenance)
    change_due :due_set, { due_on: required_due(:due_set, on), due_suggested: false, due_reason: nil }, **provenance
  end

  def suggest_due(on, reason:, **provenance)
    refuse_to(:due_suggested, :suggest_agent_only) unless Current.agent_voice?
    change_due :due_suggested, { due_on: required_due(:due_suggested, on), due_suggested: true, due_reason: reason }, **provenance
  end

  # The suggestion turns firm, and keeps the reason it was suggested for.
  def confirm_due(**provenance)
    require_owner_voice(:due_confirmed, :confirm_owner_only)
    refuse_to(:due_confirmed, :confirm_owner_only) unless open? && due_suggested?
    change_due :due_confirmed, { due_suggested: false }, **provenance
  end

  def clear_due(**provenance)
    change_due :due_cleared, { due_on: nil, due_suggested: false, due_reason: nil }, **provenance
  end

  def restore_due(event, **provenance)
    unless event.eventable_type == "Task" && event.eventable_id == id && event.action.in?(DUE_ACTIONS)
      raise ArgumentError, "not a due change of #{code}: #{event.action}"
    end

    before = event.particulars.fetch("before").symbolize_keys
    require_owner_gate(:due_restored, :restore_due_owner_only) if [ due_state, before ].any? { firm_due?(it) }

    change_due :due_restored, before, **provenance
  end

  def late?
    days_late.positive?
  end

  def days_late
    if open? && !parked? && due_on && due_on < Current.today
      (Current.today - due_on).to_i
    else
      0
    end
  end

  def due_state
    { due_on:, due_suggested:, due_reason: }
  end

  private
    def firm_due?(due)
      due[:due_on].present? && !due[:due_suggested]
    end

    def required_due(verb, on)
      DueDate.parse(on) || refuse_to(verb, :due_required, field: :due_on)
    end

    def change_due(verb, changes, prov: nil, source: nil, occurred_on: nil)
      transaction do
        before = due_state
        update!(changes)
        track_event verb, particulars: { before:, after: due_state }, prov:, source:, occurred_on:
      end
    end
end
