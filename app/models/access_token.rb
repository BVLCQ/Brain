# A bearer token an agent or an Auto-sync run signs its work with (spec/03 §3, F-03, F-04, L-02): its scopes, the
# presence it speaks with, and the name its events carry. Brain keeps only the token's SHA-256 digest: the token itself
# exists once, on the record that issued it, or never reaches Brain at all when a terminal made it (`brain auth login`
# brings only its digest).
#
# Issuing is the owner's act in person (his session, never an agent relaying him), so no token can mint or widen another.
# The one exception is the system's: it gives each Auto-sync run a short-lived `unattended` token.
class AccessToken < ApplicationRecord
  include Eventable

  # `read` is the default, `write` is opt-in per connection (F-03), `relay` may relay the owner's acts (D-06).
  SCOPES = %w[ read write relay ].freeze
  # What a new token's switches start at (spec/03 §3, the owner's pick C of `cfg-agentes`): reading and relaying, writing
  # off. The owner turns either off, or writing on, before he clicks.
  DRAFT_SCOPES = %w[ read relay ].freeze
  # Who a token speaks as: an agent, or an Auto-sync run nobody is present for (D-10).
  PRESENCES = %w[ agent unattended ].freeze
  # The longest an Auto-sync run's token lives; the run's end revokes it sooner.
  RUN_LIFETIME = 4.hours
  # What a terminal sends instead of its token: the SHA-256 digest, in hex.
  DIGEST = /\A[0-9a-f]{64}\z/
  NAME_MAX = 80
  # How stale `last_used_at` may get before a use writes it again: Agentes shows it to the minute, not to the request.
  USE_GRANULARITY = 5.minutes

  acts :issued, as: :owner_act, undo: ->(_event, **_provenance) { revoke }
  acts :revoked, as: :owner_act, irreversible: "a revoked token stays revoked: the agent is given a new one"

  belongs_to :harness, optional: true

  attr_reader :token

  normalizes :name, with: ->(name) { name.to_s.squish }

  validates :token_digest, presence: true, uniqueness: true, format: { with: DIGEST, allow_blank: true }
  validates :name, presence: true, length: { maximum: NAME_MAX }
  validates :presence, inclusion: { in: PRESENCES }
  validate :scopes_known, :run_bounded

  before_validation :generate_token, on: :create, unless: :token_digest?

  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  # Those he made from "Outro agente", for an agent Brain does not connect by itself: what their issue recorded. A terminal's,
  # one of the tokens' card and one from before the origin was recorded have none, and are not told apart.
  scope :for_other_agent, -> do
    where(id: Event.where(eventable_type: name, action: "access_token_issued").where("json_extract(particulars, '$.origin') = ?", Harness::Roster::OTHER).select(:eventable_id))
  end

  class << self
    # The owner, in person, gives an agent a token: a new one, shown once (`token`), or the one a terminal made, by its
    # digest (`brain auth login`), so that token never travels. `origin` is the card that asked, when it matters later.
    def issue(scopes:, name: nil, harness: nil, expires_at: nil, digest: nil, origin: nil)
      refuse_unless_voice "owner"

      record scopes:, name: name.presence || harness&.name, harness:, expires_at:, token_digest: digest, origin:
    end

    # The system gives an Auto-sync run its token (D-10, L-02): unattended, read and write, never relay, and gone by
    # `expires_at` at the latest.
    def issue_run(name:, expires_at:)
      refuse_unless_voice "system"

      record scopes: %w[ read write ], name:, presence: "unattended", expires_at:
    end

    # The live token this is, or nil. The digest is looked up by its unique index and compared again in constant time.
    def authenticate(token)
      if token.present?
        digest = digest(token)
        found = active.find_by(token_digest: digest)
        found if found && ActiveSupport::SecurityUtils.secure_compare(found.token_digest, digest)
      end
    end

    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end

    # The boot sweep's other half (config/initializers/runs.rb): a run token whose run no longer holds its lock — the
    # run ended, or was interrupted and nobody is running it — is revoked here, when the step's own ensure never got to
    # (a SIGKILL); a token whose run holds its lock stays. The run is the one the token's name carries (Harness::AgentStep
    # names it with Run#code); a token no name ties to a run is left to its expiry, and a token already revoked or
    # expired is no concern of this.
    def revoke_ended_run_tokens
      Current.set(presence: "system") do
        where(presence: "unattended").active.find_each do |token|
          run = token.run or next
          token.revoke unless run.active? && Run::Lock.held?(run)
        end
      end
    end

    # Minting and revoking are never an agent's: not alone, not relaying the owner, not as an extension, not unattended.
    def refuse_unless_voice(*voices)
      unless voices.include?(Current.voice)
        raise Brain::Error::ForbiddenPresence, I18n.t("access_tokens.refusals.voice")
      end
    end

    private
      def record(origin: nil, **attributes)
        transaction do
          create!(**attributes).tap do |access_token|
            access_token.track_event :issued, particulars: { **access_token.state, origin: }.compact
          end
        end
      end
  end

  # Irreversible: a revoked token stays revoked, and the agent is given a new one. The owner revokes in person; the
  # system revokes a run's token when the run ends.
  def revoke(source: nil)
    self.class.refuse_unless_voice "owner", "system"

    transaction do
      update!(revoked_at: Time.current)
      track_event :revoked, source:, particulars: state
    end
  end

  def revoked?
    revoked_at.present?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def allows?(scope)
    scopes.include?(scope.to_s)
  end

  # Who the token's events name (F-04): its harness, else its own name.
  def signer
    harness&.slug || name
  end

  # The run this token was minted for (Harness::AgentStep): the one its name ends with, as Run#code writes it. nil for a
  # token no name ties to a run.
  def run
    Run.find_by(id: name[/\brun-(\d+)\z/, 1])
  end

  # Brain's own bookkeeping, with no event: when the token was last used, kept to Agentes' granularity.
  def note_use
    if last_used_at.nil? || last_used_at < USE_GRANULARITY.ago
      update_column :last_used_at, Time.current
    end
  end

  # What the events record of the token: never the token, never its digest.
  def state
    { name:, scopes:, presence:, harness: harness&.slug, expires_at: expires_at&.iso8601 }.compact
  end

  def serializable_hash(...)
    super.except("token_digest")
  end

  private
    def generate_token
      @token = SecureRandom.base58(40)
      self.token_digest = self.class.digest(token)
    end

    def scopes_known
      unless scopes.is_a?(Array) && scopes.any? && (scopes - SCOPES).none?
        errors.add(:scopes, :inclusion)
      end
    end

    # A run's token is short-lived and never relays the owner (D-10).
    def run_bounded
      if presence == "unattended"
        errors.add(:scopes, :relay_unattended) if scopes.is_a?(Array) && allows?(:relay)
        errors.add(:expires_at, :run_lifetime, hours: RUN_LIFETIME.in_hours.to_i) if expires_at.nil? || expires_at > RUN_LIFETIME.from_now
      end
    end
end
