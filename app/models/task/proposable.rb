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
end
