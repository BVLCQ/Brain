# A person a task involves besides its owner.
class Involvement < ApplicationRecord
  belongs_to :task
  belongs_to :person

  validates :person_id, uniqueness: { scope: :task_id }
end
