# How a task was closed, and with what outcome. Reopening the task forgets it; the history keeps it.
class Closure < ApplicationRecord
  belongs_to :task

  validates :how, :closed_on, presence: true
end
