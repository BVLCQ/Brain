# A person who made a decision (Brain 2's `decided_by`).
class Decider < ApplicationRecord
  belongs_to :decision
  belongs_to :person

  validates :person_id, uniqueness: { scope: :decision_id }
end
