# Closing says how and with what outcome (Brain 2's `action close`, `how` defaulting to "concluída"). It marks each
# open task it unblocks with a note from the system, and never closes them (G-10).
#
# It is an autonomous change (ADR-0003, class 2): an agent or an Auto-sync run closes alone only on a hard signal, the
# Evidence it passes (a tracker card in Done, a merged PR, a meeting that happened, the owner saying so; D-01).
module Task::Closeable
  extend ActiveSupport::Concern

  included do
    acts :closed, as: :autonomous, undo: ->(event, **provenance) { reopen(reason: event.undo_reason, **provenance) }

    has_one :closure, dependent: :destroy

    scope :closed_since, ->(date) { joins(:closure).where(closures: { closed_on: date.. }) }
  end

  def close(how: nil, outcome: nil, evidence: nil, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:closed, :not_open, status:) unless open?

    transaction do
      how = how.presence || I18n.t("tasks.closure.default_how")
      before = status
      create_closure!(how:, outcome:, closed_on: occurred_on || Current.today)
      update!(status: "fechada")

      unblocked = unblocks.active.order(:code).to_a
      track_event :closed, prov:, source:, occurred_on:, evidence:,
        particulars: { how:, outcome:, before: { status: before }, unblocked: unblocked.map(&:code) }.compact_blank
      unblocked.each { it.note_unblocked_by(self) }
    end
  end

  def closed?
    status == "fechada"
  end
end
