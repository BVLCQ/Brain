# One task blocking another: `blocked` is blocked by `blocker`, and `blocker` unblocks `blocked` (G-10).
class TaskBlock < ApplicationRecord
  belongs_to :blocker, class_name: "Task"
  belongs_to :blocked, class_name: "Task"

  validates :blocker_id, uniqueness: { scope: :blocked_id }
  validate :not_itself

  private
    def not_itself
      errors.add(:blocker, :itself) if blocker_id && blocker_id == blocked_id
    end
end
