# An agent connected on Configurações › Agentes (F-09): what it is and what Brain installed for it. Its slug signs the
# events its tokens record (F-04), and names the file its token lives in (Harness::TokenFile).
class Harness < ApplicationRecord
  include Eventable
  include Connectable
  include Drifting
  include Named
  include Permissible

  AGENT_KINDS = %w[ claude-code codex cursor hermes outro ].freeze

  # What this machine is to Configurações › Agentes: the home, the PATH, the CLI wrapper (Harness::Machine). Tests hand
  # it a fake.
  mattr_accessor :machine, default: Harness::Machine.new

  has_many :access_tokens

  validates :slug, presence: true, uniqueness: true, format: { with: Person::SLUG, allow_blank: true }
  validates :name, presence: true
  validates :agent_kind, inclusion: { in: AGENT_KINDS }

  # What kind of agent signs its work with this name (F-04, Current.actor_name): its harness's, or, for the token of a run
  # Brain started, the kind of the agent running it. Nil for a name that says no agent Brain knows.
  def self.kind_signing_as(name)
    if name.present?
      harness = find_by(slug: name) || AccessToken.where(presence: "unattended", name:).order(:id).last&.run&.harness
      harness&.agent_kind || Harness::Agent[name]&.kind
    end
  end
end
