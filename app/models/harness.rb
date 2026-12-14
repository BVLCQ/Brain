# An agent connected on Configurações › Agentes (F-09): what it is and what Brain installed for it. Its slug signs the
# events its tokens record (F-04).
class Harness < ApplicationRecord
  AGENT_KINDS = %w[ claude-code codex cursor hermes outro ].freeze

  has_many :access_tokens

  validates :slug, presence: true, uniqueness: true, format: { with: Person::SLUG, allow_blank: true }
  validates :name, presence: true
  validates :agent_kind, inclusion: { in: AGENT_KINDS }
end
