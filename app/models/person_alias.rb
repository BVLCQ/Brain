# Another name a person answers to, kept with its folded form. Two people may share an alias: resolving it is then
# ambiguous, and the resolver asks instead of guessing.
class PersonAlias < ApplicationRecord
  belongs_to :person

  before_validation { self.folded_name = Folding.fold(name) }

  validates :name, :folded_name, presence: true
  validates :folded_name, uniqueness: { scope: :person_id }
end
