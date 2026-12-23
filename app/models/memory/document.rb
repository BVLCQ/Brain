# What Brain last handed a memory bank for one document (spec/05 §2): the signature it sent, and where that store
# stands. It is bookkeeping, not a fact: memory is derived from the database, so these rows record no event, and a
# rebuild starts them over (H-02).
class Memory::Document < ApplicationRecord
  STATES = %w[ queued stored failed ].freeze

  # How long a document waits before the next try, by the number of tries that failed so far.
  BACKOFF = [ 1.minute, 5.minutes, 30.minutes, 2.hours, 12.hours ].freeze

  validates :bank, inclusion: { in: Brain::Extensions::MemoryProvider::BANKS }
  validates :state, inclusion: { in: STATES }
  validates :document_id, :signature, presence: true

  scope :queued, -> { where(state: "queued") }

  # Every row by its bank and document id.
  def self.keyed
    all.index_by { [ it.bank, it.document_id ] }
  end

  # Another database's account of the server, in place of this one's: a restore changes Brain's databases and not the server,
  # so what the server holds is what the Brain that was there says (Backup::Restore::Outcome).
  def self.take_over(rows)
    transaction do
      delete_all
      insert_all!(rows) if rows.any?
    end
  end

  # Sent again only when the bank never got this signature, or its last store failed, and never while it waits.
  def sendable?(signature, now = Time.current)
    !waiting?(now) && (self.signature != signature || state == "failed")
  end

  def waiting?(now = Time.current)
    retry_at.present? && retry_at > now
  end

  def queue(signature, operation_id)
    update!(signature:, operation_id:, state: "queued", attempts: 0, retry_at: nil, last_error: nil)
  end

  def confirm(signature = self.signature, now: Time.current)
    update!(signature:, operation_id: nil, state: "stored", attempts: 0, retry_at: nil, last_error: nil, stored_at: now)
  end

  # A store that failed: each try waits longer than the one before.
  def retry_later(error, signature: self.signature, now: Time.current)
    wait(error, now:, signature:, operation_id: nil, state: "failed")
  end

  # A forget that did not go through leaves the document where it was, and waits as a failed store does.
  def retry_forget_later(error, now: Time.current)
    wait(error, now:)
  end

  private
    def wait(error, now:, **changes)
      update!(**changes, attempts: attempts + 1, last_error: error.to_s.first(500), retry_at: now + BACKOFF[[ attempts, BACKOFF.size - 1 ].min])
    end
end
