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

  # When a document was stored that another Brain handed the server, before an import or the way back from one: the same code is
  # another record there. It stays so until this Brain's own store is confirmed, or the document is forgotten.
  ANOTHERS = Time.at(0).utc.freeze

  # The row that says that the server has documents nobody told Brain of: it is none itself, goes from Brain to Brain with the rows, and
  # goes away when the server is made anew or emptied (Memory::Sync#rebuild).
  UNTOLD = { bank: "memory", document_id: "?" }.freeze

  # The row of his yes to the LLM (Memory::Agreement), which is no document either.
  AGREED = { bank: "memory", document_id: "!" }.freeze

  # The signature of a document whose copy on the server is still to go: one a rebuild sends again, or one of no record of Brain's that he
  # agreed to delete.
  TO_CLEAR = "?"

  scope :told, -> { where.not(document_id: [ UNTOLD, AGREED ].pluck(:document_id)) }
  scope :queued, -> { where(state: "queued") }
  scope :of_another, -> { where(stored_at: ANOTHERS) }
  # What the memory bank has that the LLM is not to go over.
  scope :to_go, -> { told.where(bank: "memory").merge(where(signature: Memory::Reading::READINGS.map { Memory::Reading.sign(TO_CLEAR, it) }).or(of_another)) }

  # Every row by its bank and document id.
  def self.keyed
    told.index_by { [ it.bank, it.document_id ] }
  end

  def self.untold? = exists?(UNTOLD)

  # The account of the server is lost: what this Brain says it has may be another's by now.
  def self.lose_track
    create_with(signature: "?", state: "failed").find_or_create_by!(UNTOLD)
  end

  # Another database's account of the server, in place of this one's: a restore changes Brain's databases and not the server,
  # so what the server holds is what the Brain that was there says (Backup::Restore::Outcome). With `another`, that Brain is another one:
  # none of its documents is this one's, but for those this one had stored itself and nobody changed since, nor is his yes to that one. Whatever
  # copy the rows come from, a yes that ended meanwhile is written back ended.
  def self.take_over(rows, another: false)
    transaction do
      rows = rows.reject { it["document_id"] == AGREED[:document_id] } if another
      rows = keyed.then { |own| rows.map { it["document_id"] == UNTOLD[:document_id] ? it : whose(it, own[it.values_at("bank", "document_id")]) } } if another
      rows = rows.map { it["document_id"] == AGREED[:document_id] && Memory::Agreement.over?(it) ? it.merge("state" => "failed") : it }
      delete_all
      insert_all!(rows) if rows.any?
    end
  end

  def self.whose(row, own)
    if own&.signature == row["signature"] && own.stored_at && !own.of_another?
      row.merge("stored_at" => own.stored_at)
    else
      row.merge("stored_at" => ANOTHERS, "state" => "stored", "operation_id" => nil, "attempts" => 0, "retry_at" => nil, "last_error" => nil)
    end
  end
  private_class_method :whose

  # The server is back: what waited for it waits no more.
  def self.wake = where.not(retry_at: nil).update_all(retry_at: nil)

  # The signature of the text, whichever way it was read (Memory::Reading).
  def text_signature = Memory::Reading.text_of(signature)

  def to_clear? = text_signature == TO_CLEAR && !of_another?

  # Sent again only when the bank never got this signature, or its last store failed, and never while it waits.
  def sendable?(signature, now = Time.current)
    !waiting?(now) && (text_signature != signature || state == "failed" || (of_another? && state == "stored"))
  end

  def of_another? = stored_at == ANOTHERS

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
