# A bearer token an agent or an Auto-sync run signs its work with (F-04). Brain keeps only the token's digest: the
# token itself exists once, on the record that issued it, to be handed over.
class AccessToken < ApplicationRecord
  include Eventable

  # `read` is the default, `write` is opt-in per connection (F-03), `relay` may relay the owner's acts (D-06).
  SCOPES = %w[ read write relay ].freeze

  acts :issued, as: :owner_act, undo: ->(_event, **_provenance) { revoke }
  acts :revoked, as: :owner_act, irreversible: "a revoked token stays revoked: the agent is given a new one"

  belongs_to :harness, optional: true

  attr_reader :token

  validates :token_digest, presence: true, uniqueness: true
  validate :scopes_known

  before_validation :generate_token, on: :create

  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }

  class << self
    def issue(scopes:, harness: nil, expires_at: nil)
      transaction do
        create!(scopes:, harness:, expires_at:).tap do |access_token|
          access_token.track_event :issued, particulars: { scopes: access_token.scopes, harness: harness&.slug }
        end
      end
    end

    def authenticate(token)
      active.find_by(token_digest: digest(token)) if token.present?
    end

    def digest(token)
      Digest::SHA256.hexdigest(token.to_s)
    end
  end

  # Irreversible: a revoked token stays revoked, and the agent is given a new one.
  def revoke
    transaction do
      update!(revoked_at: Time.current)
      track_event :revoked
    end
  end

  def revoked?
    revoked_at.present?
  end

  def allows?(scope)
    scopes.include?(scope.to_s)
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
end
