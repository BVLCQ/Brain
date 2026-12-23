# Due dates (G-09, #69). A due is firm, which only the owner's word makes it, or the suggestion of an agent alone or an
# unattended run, with the reason it rests on, purple until he confirms it. A firm due stays until he changes it: an
# agent's date for that task waits beside it as a `mudar-prazo` proposal, which he accepts or rejects (Q-39). Every
# change records the due before and after, and `restore_due` brings back the one an event replaced: the inverse of each
# of them. Restoring takes a firm due away or makes one firm with no confirmation asked, so it takes the owner's voice
# when either side is firm (#55, ADR-0003); an agent alone undoes only its own change between suggestions.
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
    refuse_over_owner(:due_set, :set_due_owner_only) if Current.agent_voice?
    change_due :due_set, { due_on: required_due(:due_set, on), due_suggested: false, due_reason: nil }, **provenance
  end

  # An agent's date. Over a firm one it only waits, as a proposal; the date the task already has records nothing, unless
  # the suggestion comes with another reason. One the owner turned down does not come back for the same reason.
  def suggest_due(on, reason:, **provenance)
    refuse_to(:due_suggested, :suggest_agent_only) unless Current.agent_voice?
    on = required_due(:due_suggested, on)

    unless on == due_on && (!due_suggested? || reason.blank? || same_reason?(reason, due_reason))
      refuse_to(:due_suggested, :due_reason_required, field: :due_reason) if reason.blank?
      refuse_turned_down(:due_suggested, on, reason)

      if firm_due?(due_state)
        propose_due(on, reason:, **provenance)
      else
        change_due :due_suggested, { due_on: on, due_suggested: true, due_reason: reason }, **provenance
      end
    end
  end

  # What the owner did to the date, the oldest first: by the due's own verbs, or by a merge, or the undo of one, that changed
  # it (Task::Merge).
  def owner_due_changes(since: 0)
    owner_events(*DUE_ACTIONS, "task_merged", "task_unmerged", since:).select { due_change(it) }
  end

  # The dates an agent proposed that wait for the owner beside the firm one.
  def due_proposals
    proposals.pending.where(kind: "mudar-prazo").order(:code)
  end

  # The suggestion turns firm, and keeps the reason it was suggested for. `seen` is the date he confirms: an agent may have
  # suggested another since his page was drawn, and he never confirms one he did not see.
  def confirm_due(seen: due_on, **provenance)
    require_owner_voice(:due_confirmed, :confirm_owner_only)
    refuse_to(:due_confirmed, :confirm_owner_only) unless open? && due_suggested?
    refuse_to(:due_confirmed, :due_changed, field: :due, day: due_on.strftime("%d/%m/%Y")) if DueDate.parse(seen) != due_on
    change_due :due_confirmed, { due_suggested: false }, **provenance
  end

  def clear_due(**provenance)
    refuse_over_owner(:due_cleared, :clear_due_owner_only) if Current.agent_voice? && firm_due?(due_state)
    change_due :due_cleared, { due_on: nil, due_suggested: false, due_reason: nil }, **provenance
  end

  def restore_due(event, **provenance)
    unless event.eventable_type == "Task" && event.eventable_id == id && event.action.in?(DUE_ACTIONS)
      raise ArgumentError, "not a due change of #{code}: #{event.action}"
    end

    before = event.particulars.fetch("before").symbolize_keys
    require_owner_gate(:due_restored, :restore_due_owner_only) if [ due_state, before ].any? { firm_due?(it) }
    refuse_turned_down(:due_restored, before[:due_on].to_date, before[:due_reason]) if Current.agent_voice? && before[:due_suggested]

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

  def firm_due_on
    due_on unless due_suggested?
  end

  def due_state
    { due_on:, due_suggested:, due_reason: }
  end

  private
    # The due before and after an event, or nil when it left it as it was. Undoing a merge records what it put back, which the
    # merge's own event keeps.
    def due_change(event)
      sides = event.particulars.values_at("before", "after")

      if event.action == "task_unmerged"
        merging = events.where(action: "task_merged", id: ...event.id).order(id: :desc).find { it.particulars["from"] == event.particulars["from"] }
        sides = Array(event.particulars["restored"]).include?("due_on") && merging ? merging.particulars.values_at("after", "before") : [ {}, {} ]
      end

      sides = sides.map { it.slice(*Task::DUE_FIELDS) }
      sides if sides.uniq.many?
    end

    def firm_due?(due)
      due[:due_on].present? && !due[:due_suggested]
    end

    # One waits at a time: the date proposed again for the same reason stands as it is, and another date, or the same with a
    # new reason, takes the place of the last, unless the owner had put that one back in the queue himself.
    def propose_due(on, reason:, **provenance)
      refuse_to(:due_suggested, :not_open, status:) unless open?

      transaction do
        waiting = due_proposals.to_a
        unless waiting.any? { proposes?(it, on, reason) }
          waiting.reject { it.owner_events("proposal_reopened").any? }
            .each { it.expire(reason: I18n.t("tasks.due.proposal_replaced"), **provenance) }
          Proposal.propose(kind: "mudar-prazo", target: self, due_on: on, evidence: reason,
            summary: I18n.t("tasks.due.proposal", code:, day: on.strftime("%d/%m/%Y")), **provenance)
        end
      end
    end

    # No way back for it: neither suggested again nor restored by the undo of an agent's own older step.
    def refuse_turned_down(verb, on, reason)
      refuse_to(verb, :due_turned_down, field: :due_reason, day: on.strftime("%d/%m/%Y")) if due_turned_down?(on, reason)
    end

    # Whether he turned this very suggestion down, the date and the reason, whatever its source and however it reached him:
    # his last word on it on the task was to take it off or put another in its place, or he answered the proposal of it.
    def due_turned_down?(on, reason)
      states = owner_due_changes.map { |event| due_change(event).map { suggestion?(it, on, reason) } }

      states.reverse_each.find(&:any?) == [ true, false ] ||
        proposals.where(kind: "mudar-prazo").where.not(status: "aberta").any? { proposes?(it, on, reason) && turned_down_by_owner?(it) }
    end

    # He rejected or withdrew it, or the sweep settled it by what he did to the date since it last went in the queue; not one
    # an agent replaced, nor one swept because the task closed, whatever he did to the date afterwards. A date he accepted is
    # turned down only once he himself moves the task off it: an agent's merge that did is no answer of his.
    def turned_down_by_owner?(proposal)
      *, queued, settled = proposal.events.order(:id).to_a

      if proposal.status == "aceita"
        moved_off?(proposal.due_on, since: settled.id)
      else
        settled&.by_owner? || (settled&.action == "proposal_superseded" && owner_due_changes(since: queued.id).any? { it.id < settled.id })
      end
    end

    def moved_off?(on, since:)
      owner_due_changes(since:).any? { |event| due_change(event).map { it["due_on"] == on.iso8601 } == [ true, false ] }
    end

    def proposes?(proposal, on, reason)
      proposal.due_on == on && same_reason?(proposal.evidence, reason)
    end

    def suggestion?(due, on, reason)
      due["due_on"] == on.iso8601 && same_reason?(due["due_reason"], reason)
    end

    # The same words, whatever their case, accents, spaces and punctuation. A symbol is a word of its own (R$ is not US$, > is
    # not <), and so is the minus of a number (-5 is not 5).
    def same_reason?(one, other)
      words(one) == words(other)
    end

    def words(text)
      Folding.fold(text.to_s.gsub(/\p{Cf}/, "")).gsub(/(?<![\p{L}\p{N}])[-–](?=\d)/, "−").gsub(/(?:[^\p{L}\p{N}\p{S}]|[`^~|])+/, " ").strip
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
