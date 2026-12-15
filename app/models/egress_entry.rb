# The egress register (H-06, spec/01 §7): one row per `Outbound` call, allowed or refused. It keeps when, the purpose,
# the host, whether the host is `local` (loopback) or `remote`, the bytes the request body sent and the payload class.
# It never keeps the content: no path, query, header or body. Like events, a row is never changed once written.
class EgressEntry < ApplicationRecord
  CLASSIFICATIONS = %w[ local remote ].freeze

  # What kind of data the request carries, so Privacidade can say it in plain words: nothing of the owner's (`none`),
  # facts about the setup such as versions, counts or model names (`metadata`), or the owner's own text (`owner_text`).
  PAYLOAD_CLASSES = %w[ none metadata owner_text ].freeze

  validates :host, presence: true
  validates :classification, inclusion: { in: CLASSIFICATIONS }
  validates :allowed, inclusion: { in: [ true, false ] }
  validates :bytes_out, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :payload_class, inclusion: { in: PAYLOAD_CLASSES }
  validate :purpose_is_on_the_list

  scope :local, -> { where(classification: "local") }
  scope :remote, -> { where(classification: "remote") }
  scope :allowed, -> { where(allowed: true) }
  scope :refused, -> { where(allowed: false) }

  def readonly?
    persisted? || super
  end

  private
    def purpose_is_on_the_list
      errors.add(:purpose, :inclusion) unless Outbound.purpose?(purpose)
    end
end
