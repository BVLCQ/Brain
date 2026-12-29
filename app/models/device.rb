# A phone of the owner's that he let into this Brain (N-14, ADR-0035 items 6, 7 and 10). The row that waits for the pairing is the
# one that he authorises, and it stays after he takes the access away, so what was done from it keeps its name.
#
# Brain keeps the digests of its code and of its session, never either of them.
class Device < ApplicationRecord
  include Eventable
  include Pairing, Access

  STATUSES = %w[ pareando autorizado retirado ].freeze
  # What the page that installs it has words for (P8-18).
  KINDS = %w[ iphone android outro ].freeze
  # A SHA-256, in hex.
  DIGEST = AccessToken::DIGEST
  NAME_MAX = 80

  brain2_words none: "Brain 2 had no phone"

  # What was done from it (`events` are what was done to it), which is why its row is never deleted once it was in.
  has_many :events_from_it, class_name: "Event", dependent: :restrict_with_exception

  normalizes :name, with: ->(name) { name.to_s.squish.presence }

  validates :status, inclusion: { in: STATUSES }
  validates :name, length: { maximum: NAME_MAX }
  validates :name, presence: true, unless: :pairing?
  validates :kind, inclusion: { in: KINDS }, unless: :pairing?
  validates :code_digest, :session_digest, format: { with: DIGEST }, allow_nil: true

  def pairing?
    status == "pareando"
  end

  def serializable_hash(...)
    super.except("code_digest", "session_digest")
  end
end
