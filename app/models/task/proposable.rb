# The proposals about a task: as their target, or as the task that stays when a duplicate goes. Every change to a task
# sweeps, in the same transaction, the open proposals it made obsolete (Proposal::Sweepable; Brain 2's record batch,
# R01-16).
module Task::Proposable
  extend ActiveSupport::Concern

  included do
    has_many :proposals, foreign_key: :target_id, inverse_of: :target, dependent: :restrict_with_exception
    has_many :proposals_kept, class_name: "Proposal", foreign_key: :into_id, inverse_of: :into, dependent: :restrict_with_exception
  end

  def track_event(...)
    super.tap { Proposal.sweep(Proposal.about(self)) }
  end

  # What each act on this task will settle (Proposal::Settlement), for the gate of the proposal that asks it to say.
  # Closing also writes a note on each
  # open task this one blocks, which sweeps that task's proposals.
  def settled_by_closing(**act)
    Proposal::Settlement.of([ self, *unblocks.active ], leaving: { self => "fechada" }, **act)
  end

  def settled_by_dropping(duplicate_of: nil, **act)
    Proposal::Settlement.of([ self ], leaving: { self => "descartada" }, into: duplicate_of, **act)
  end

  # An act that leaves it open, as it is or reopened.
  def settled_by_touching(**act)
    Proposal::Settlement.of([ self ], leaving: { self => open? ? status : "aberta" }, touching: [ self ], **act)
  end
end
