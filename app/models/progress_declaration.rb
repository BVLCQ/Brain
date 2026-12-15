# A percentage the owner declared for a goal or a project (Brain 2's `progress.declared`), with a note. It is shown
# beside the computed progress and never replaces it (K-01): the model computes the progress, never the input. The
# node declares and retracts it (PlanNode).
class ProgressDeclaration < ApplicationRecord
  belongs_to :node, polymorphic: true

  validates :pct, numericality: { only_integer: true, in: 0..100 }
  validates :declared_on, presence: true
  validates :node_type, inclusion: { in: %w[ Goal Project ] }

  # What the events record of it.
  def state
    { pct:, note:, declared_on: declared_on.iso8601 }.compact
  end
end
