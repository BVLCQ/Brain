# Closing says how and with what outcome (Brain 2's `action close`, `how` defaulting to "concluída"). It marks each
# open task it unblocks with a note from the system, and never closes them (G-10).
#
# It is an autonomous change (ADR-0003, class 2): an agent or an Auto-sync run closes alone only on a hard signal, the
# Evidence it passes (a tracker card in Done, a merged PR, a meeting that happened, the owner saying so; D-01), and never
# a task it only watches (G-10: `watching` is never auto-closed). A close the owner took back, or rejected as a proposal, is
# not repeated on the same signal (Evidence#same_signal?, D-11); a different one still closes.
#
# The rich close (D-02, P4-09) also links the documents that show it (`documents`, the originals' codes) and records the
# win, or updates the one the task has: its title, the outcome as its result, the impact (how it moves the organisation's
# needle), and the signal and the documents as its evidence. Undoing the close reopens the task and takes back what the
# close did to the win, while the win still holds it.
module Task::Closeable
  extend ActiveSupport::Concern

  # The most documents a close links (review pitfall 3).
  DOCUMENTS_MAX = 20

  included do
    acts :closed, as: :autonomous, undo: ->(event, **provenance) {
      reopen(reason: event.undo_reason, **provenance)
      take_back_win(event, **provenance)
    }

    has_one :closure, dependent: :destroy

    scope :closed_since, ->(date) { joins(:closure).where(closures: { closed_on: date.. }) }
  end

  def close(how: nil, outcome: nil, evidence: nil, documents: [], win: nil, impact: nil, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:closed, :not_open, status:) unless open?
    refuse_to(:closed, :watching_never_alone) if list == "watching" && Current.agent_voice?
    keep_reopened(evidence) if evidence.is_a?(Evidence) && Current.agent_voice?
    documents = closing_documents(documents)

    transaction do
      how = how.presence || I18n.t("tasks.closure.default_how")
      before = status
      create_closure!(how:, outcome:, closed_on: occurred_on || Current.today)
      update!(status: "fechada")

      won = record_win(win, outcome:, impact:, evidence:, documents:, prov:, source:, occurred_on:) if win.present? || impact.present?
      unblocked = unblocks.active.order(:code).to_a
      track_event :closed, prov:, source:, occurred_on:, evidence:,
        particulars: { how:, outcome:, before: { status: before }, unblocked: unblocked.map(&:code), documents: documents.map(&:code),
          win: won&.eventable&.code, win_event_id: won&.id }.compact_blank
      unblocked.each { it.note_unblocked_by(self) }
    end
  end

  def closed?
    status == "fechada"
  end

  private
    def keep_reopened(signal)
      if closes_taken_back.any? { it.same_signal?(signal) }
        refuse_over_owner(:closed, :signal_taken_back)
      elsif (rejected = proposals.where(kind: "fechar-acao").find { it.rejected_by_owner? && signal.cited_in?(it.summary, it.evidence, it.source) })
        refuse_over_owner(:closed, :signal_rejected, proposal: rejected.code)
      end
    end

    # The signals of every close before the owner last reopened it.
    def closes_taken_back
      if (reopened = owner_events("task_reopened").last)
        closes = events.where(action: "task_closed", id: ...reopened.id)
        Evidence.includes(:original).where(id: closes.map { it.particulars["evidence_id"] }.compact)
      else
        []
      end
    end

    # The originals a close links, each once, by any form of their codes.
    def closing_documents(codes)
      codes = Array(codes).map { Codes.parse(it) || it.to_s }.uniq
      refuse_to(:closed, :too_many_documents, field: :documents, max: DOCUMENTS_MAX) if codes.size > DOCUMENTS_MAX
      found = Original.where(code: codes).index_by(&:code)

      if (missing = codes.find { !found.key?(it) })
        refuse_to(:closed, :document_unknown, field: :documents, value: missing)
      else
        codes.map { found.fetch(it) }
      end
    end

    # Records the win the close came to, or updates the task's own (the latest), and returns the event that did it: none
    # when the update changed nothing. Its evidence is where the signal is and the documents, each once, after what the
    # win already cited, which an update keeps.
    def record_win(title, outcome:, impact:, evidence:, documents:, prov:, source:, occurred_on:)
      cited = [ evidence&.reference, *documents.map(&:code) ].compact_blank.uniq.join(", ").presence
      changes = { title: title.presence, result: outcome.presence, impact: impact.presence }.compact

      if (win = wins.order(:id).last)
        changes[:evidence] = [ win.evidence.presence, cited ].compact.join(" · ") if cited && !win.evidence.to_s.include?(cited)
        win.revise(**changes, prov:, source:, occurred_on:)
      else
        Win.record(**changes, title: changes[:title] || self.title, evidence: cited, ref: self, prov:, source:, occurred_on:).events.sole
      end
    end

    # What the close did to its win goes back with it, while the win still holds it: a win the owner changed since keeps
    # his change.
    def take_back_win(event, **provenance)
      if (won = Event.find_by(id: event.particulars["win_event_id"])) && won.undoable?
        won.undo(**provenance)
      end
    end
end
