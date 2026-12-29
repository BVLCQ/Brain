# The egress register (H-06, spec/01 §7): one row per `Outbound` call, allowed or refused, and — since P6-01c — one
# row per door run through the agent (ADR-0007), written by the runner before the agent starts. A call keeps when, the
# purpose, the host, whether the host is `local` (loopback) or `remote`, the bytes the request body sent and the
# payload class. A door run keeps what left (the payload's digest and kind, never its content), when, through which
# door, on which agent, with which tools, under which approval and whose yes it was: its `host` is nil (Brain opened
# no connection — the connector's traffic belongs to the agent, ADR-0007) and its classification says the payload was
# bound out of the machine. Like events, a row is never changed once written.
#
# A door run's `presence` is whose yes it was (the column, as Doors::Attempt's): it shadows Object#presence on a row,
# so `entry.presence` answers "owner", never the entry.
class EgressEntry < ApplicationRecord
  CLASSIFICATIONS = %w[ local remote ].freeze

  # What kind of data the request carries, so Privacidade can say it in plain words: nothing of the owner's (`none`),
  # facts about the setup such as versions, counts or model names (`metadata`), or the owner's own text (`owner_text`).
  PAYLOAD_CLASSES = %w[ none metadata owner_text ].freeze

  belongs_to :harness, optional: true
  belongs_to :approval, optional: true
  # What a door run's agent answered; nil while it works, and for good when it never did.
  has_one :attempt, class_name: "Doors::Attempt"

  validates :host, presence: true, unless: :door_run?
  validates :classification, inclusion: { in: CLASSIFICATIONS }
  validates :allowed, inclusion: { in: [ true, false ] }
  validates :bytes_out, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :payload_class, inclusion: { in: PAYLOAD_CLASSES }
  validates :payload_digest, presence: true, if: :door_run?
  validates :kind, inclusion: { in: Doors::Attempt::KINDS.keys }, if: :door_run?
  validates :presence, inclusion: { in: Current::PRESENCES }, if: :door_run?
  validates :harness, presence: true, if: :door_run?
  # Only what Auto-sync does by itself has nobody's yes to that payload (P-11): his consent to the door was to it. What he presses with no gate has no approval either (J-08).
  validates :approval, presence: true, if: -> { door_run? && presence != "unattended" && !kind.in?(Doors::Attempt::FREE) }
  validate :purpose_is_on_the_list, :tools_are_a_list, :door_columns_are_a_door_runs_alone

  scope :local, -> { where(classification: "local") }
  scope :remote, -> { where(classification: "remote") }
  scope :allowed, -> { where(allowed: true) }
  scope :refused, -> { where(allowed: false) }
  scope :door_runs, -> { where.not(door: nil).order(:created_at, :id) }
  scope :calls, -> { where(door: nil) }

  class << self
    # The register row of a door run, written before the agent starts, as every `Outbound` call's is — and even inside
    # a read that writes nothing else, for the same reason Outbound.record gives. What left is the prompt's size and
    # the payload's digest and kind; the content is never kept (pitfall 58), and whose voice ran it is Current's.
    def record_door_run(door:, kind:, payload_digest:, harness:, tools:, approval:, bytes_out: 0)
      ActiveRecord::Base.while_preventing_writes(false) do
        create!(purpose: "door.#{door}", host: nil, classification: "remote", allowed: true, bytes_out:, payload_class: "owner_text",
          door:, kind:, payload_digest:, harness:, tools:, approval:, presence: Current.presence)
      end
    end
  end

  # A door run's row: the columns that only one carries tell them apart, and the register reads them apart.
  def door_run?
    door.present?
  end

  def readonly?
    persisted? || super
  end

  private
    def tools_are_a_list
      errors.add(:tools, :invalid) unless tools.is_a?(Array) && tools.all?(String)
    end

    # A door run's purpose is its door's, `door.<name>`. It is no Outbound purpose: no call may carry it and no manifest
    # may declare it, for the connector's traffic is the agent's (ADR-0007).
    def purpose_is_on_the_list
      errors.add(:purpose, :inclusion) unless door_run? ? purpose == "door.#{door}" : Outbound.purpose?(purpose)
    end

    # An `Outbound` call's row carries no door columns, and a door run's carries the host of no call: the shapes do
    # not mix, whatever caller wrote the row.
    def door_columns_are_a_door_runs_alone
      if door_run?
        errors.add(:host, :present) if host.present?
      else
        %w[ kind payload_digest presence tools ].each { errors.add(it, :present) if public_send(it).present? }
        errors.add(:harness, :present) if harness
        errors.add(:approval, :present) if approval
      end
    end
end
