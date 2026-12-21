# An agent connected on Configurações › Agentes (F-09): what it is and what Brain installed for it. Its slug signs the
# events its tokens record (F-04), and names the file its token lives in (Harness::TokenFile).
class Harness < ApplicationRecord
  include Eventable
  include Connectable
  include Drifting
  include Permissible

  AGENT_KINDS = %w[ claude-code codex cursor hermes outro ].freeze

  # What this machine is to Configurações › Agentes: the home, the PATH, the CLI wrapper (Harness::Machine). Tests hand
  # it a fake.
  mattr_accessor :machine, default: Harness::Machine.new

  has_many :access_tokens

  validates :slug, presence: true, uniqueness: true, format: { with: Person::SLUG, allow_blank: true }
  validates :name, presence: true
  validates :agent_kind, inclusion: { in: AGENT_KINDS }
end
