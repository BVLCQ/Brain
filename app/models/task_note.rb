# A note on a task, signed by the kind of actor who wrote it (spec/02 §3).
class TaskNote < ApplicationRecord
  belongs_to :task

  validates :body, presence: true
  validates :author, inclusion: { in: Current::ACTOR_KINDS }
end
