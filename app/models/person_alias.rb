# Another name a person answers to, kept with its folded form. Two people may share an alias: resolving it is then
# ambiguous, and the resolver asks instead of guessing.
class PersonAlias < ApplicationRecord
  belongs_to :person

  before_validation { self.folded_name = Folding.fold(name) }

  validates :name, :folded_name, presence: true
  validates :folded_name, uniqueness: { scope: :person_id }

  # The person is found by every name they answer to, so a new or removed alias reindexes them. Read again, because the
  # person may be gone with it.
  after_commit { Person.find_by(id: person_id)&.reindex }
end
