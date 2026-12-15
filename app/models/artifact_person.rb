# A person an artifact concerns (Brain 2's `artifact --people`).
class ArtifactPerson < ApplicationRecord
  belongs_to :artifact
  belongs_to :person

  validates :person_id, uniqueness: { scope: :artifact_id }
end
