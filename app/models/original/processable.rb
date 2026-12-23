# The inbox (Brain 2's `raw archive`, spec/07 §2): an original waits there until the agent writes its artifact, and is
# then marked processed. Returning it to the inbox undoes processing and discarding alike.
module Original::Processable
  extend ActiveSupport::Concern

  included do
    acts :processed, as: :fact, undo: ->(event, **provenance) {
      keep_what_the_owner_did(event, :returned)
      return_to_inbox(**provenance)
    }
    acts :returned, as: :fact, undo: ->(event, **provenance) {
      before = event.particulars["before"]
      keep_what_the_owner_did(event, before["status"] == "processed" ? :processed : :discarded)
      before["status"] == "processed" ? process(**provenance) : discard(reason: before["reason"], **provenance)
    }

    scope :inbox, -> { where(status: "inbox") }
    # What still waits for the agent's artifact. `brain_inbox.list` reads the whole inbox, those with an artifact marked to
    # archive (ADR-0018 item 6).
    scope :awaiting_artifact, -> { inbox.where.missing(:artifact) }
  end

  def process(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:processed, :not_in_inbox, status:) unless inbox?
    refuse_to(:processed, :artifact_required) unless artifact

    transaction do
      update!(status: "processed")
      track_event :processed, prov:, source:, occurred_on:
    end
  end

  def return_to_inbox(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:returned, :already_in_inbox) if inbox?

    transaction do
      before = { status:, reason: discard_reason }.compact
      update!(status: "inbox", discard_reason: nil)
      track_event :returned, particulars: { before: }, prov:, source:, occurred_on:
    end
  end

  def inbox?
    status == "inbox"
  end

  def processed?
    status == "processed"
  end

  # Whether what keeps its arrival from being undone is the agent's processing, which the refusal then names: he did not do
  # it, so "what came after" would tell him nothing (Event::Undoable).
  def processed_since?(event)
    event.action == "original_captured" && processed?
  end
end
