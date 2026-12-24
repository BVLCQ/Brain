# The supersede chain (Brain 2's `decision supersede`): a decision is replaced by another, or retired with a reason
# and no successor. Either way it stops being in force (`substituida`). The chain runs one way and never loops back:
# a decision cannot supersede itself or one that already leads to it.
module Decision::Supersedable
  extend ActiveSupport::Concern

  STATUSES = %w[ ativa substituida ].freeze

  included do
    acts :superseded, as: :fact, opposite: %i[ made reinstated ], undo: ->(event, **provenance) { reinstate(reason: event.undo_reason, **provenance) }
    acts :reinstated, as: :fact, opposite: :superseded, undo: ->(event, **provenance) {
      before = event.particulars["before"]
      supersede(by: before["by"], reason: before["reason"], **{ occurred_on: before["on"].to_date }.merge(provenance))
    }

    belongs_to :superseded_by, class_name: "Decision", optional: true
    has_many :supersedes, class_name: "Decision", foreign_key: :superseded_by_id, inverse_of: :superseded_by,
      dependent: :restrict_with_exception

    scope :active, -> { where(superseded_on: nil) }
    scope :superseded, -> { where.not(superseded_on: nil) }

    validate :chain_without_cycle, if: :superseded_by_id_changed?
  end

  def status
    superseded? ? "substituida" : "ativa"
  end

  # The event of his that ended it, here or on the decision that replaced it: Brain 2 keeps `decision.made` on the new
  # decision alone (Brain2::Fold works this row's columns out from it), so his supersede is carried (D-11, #70).
  def ended_by_owner(ending = self.class.title_ending)
    super || carried_supersede.then { it if it&.by_owner? }
  end

  # His supersede, carried: nobody makes or reinstates this one again, whoever read it.
  def carried_owner_words
    carried_supersede.then { |event| next [] unless event&.by_owner?
      [ Autonomy::OwnerWord::Word.new(event:, verb: "superseded", particulars: {}) ] }
  end

  def superseded?
    superseded_on.present?
  end

  # The decisions that replaced this one, in order: for DEC-0901 → DEC-0902 → DEC-0903, [DEC-0902, DEC-0903].
  def successors
    chain = []
    successor = superseded_by
    while successor && chain.exclude?(successor) && successor != self
      chain << successor
      successor = successor.superseded_by
    end
    chain
  end

  # The decision in force where this one's chain ends.
  def in_force
    successors.last || self
  end

  def supersede(reason:, by: nil, prov: nil, source: nil, occurred_on: nil)
    successor = by && self.class.find_decision(by)
    refuse_to(:superseded, :reason_required, field: :reason) if reason.blank?
    refuse_to(:superseded, superseded_by ? :already_superseded_by : :already_superseded, by: superseded_by&.code) if superseded?
    refuse_to(:superseded, :self_supersede) if successor == self
    refuse_to(:superseded, :cycle, by: successor.code) if successor&.successors&.include?(self)

    transaction do
      update!(superseded_by: successor, superseded_on: occurred_on || Current.today, supersede_reason: reason)
      track_event :superseded, particulars: { by: successor&.code, reason: }.compact, prov:, source:, occurred_on:
    end
  end

  # Substituir (the owner's pick C of `decisoes`): a new decision takes this one's place, in the same project, for the
  # reason given. The supersede is recorded first, so it is the act the owner's gate approves; the new decision's making
  # follows in the same transaction, and it says what it superseded.
  def supersede_with(title:, reason:, decided_by:, context: nil, rationale: nil, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:superseded, :reason_required, field: :reason) if reason.blank?

    transaction do
      people = self.class.deciders_for(decided_by)
      successor = self.class.draft(title:, context:, rationale:, project:, people:, occurred_on:)
      supersede(by: successor, reason:, prov:, source:, occurred_on:)
      successor.record_making(people, supersedes: [ self ], prov:, source:, occurred_on:)
      successor
    end
  end

  # The inverse of supersede: the decision is in force again. The event keeps what superseded it.
  def reinstate(reason:, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:reinstated, :reason_required, field: :reason) if reason.blank?
    refuse_to(:reinstated, :not_superseded) unless superseded?

    transaction do
      before = { by: superseded_by&.code, on: superseded_on.iso8601, reason: supersede_reason }
      update!(superseded_by: nil, superseded_on: nil, supersede_reason: nil)
      track_event :reinstated, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end

  private
    def chain_without_cycle
      if superseded_by && (superseded_by == self || superseded_by.successors.include?(self))
        errors.add(:superseded_by, :cycle)
      end
    end

    # The `decision.made` of a later decision that names this one in `supersedes`: recorded there, read here.
    def carried_supersede
      mine = Codes.parse(code)
      Event.where(eventable_type: self.class.polymorphic_name, action: "v2_decision_made").where.not(eventable_id: id)
        .order(:id).find { |event| Codes.parse(event.particulars.dig("v2", "data", "supersedes").to_s) == mine }
    end
end
