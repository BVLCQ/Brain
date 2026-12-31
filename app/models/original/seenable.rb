# Marcar como visto (P3-12b, P2-09's "Novos, ainda não vistos"): the owner's mark that he has looked at an original —
# one from the reader, or all the news at once from Documentos. The mark is an event, never a column (C-06: rows change
# only in domain methods that record their Event; here nothing on the row changes), so the block reads the same history
# every other act writes, and Desfazer (unsee) brings a marked original back to the news. Anyone present marks it, and
# it takes nothing of anyone's back: what he saw he saw.
module Original::Seenable
  extend ActiveSupport::Concern

  SEEN_ACTS = %w[ original_seen original_unseen ].freeze

  included do
    acts :seen, as: :fact, undo: ->(_event, **provenance) { unsee(**provenance) }
    acts :unseen, as: :fact, undo: ->(_event, **provenance) { see(**provenance) }
  end

  class_methods do
    # What is still new: the last of its marks is an unseen — no mark of his yet, or one undone (Desfazer puts it back
    # in the block). A processed original he has not opened is new too, as the prototype's list of the news reads. A discarded
    # one is not, and neither is what he brought and took back.
    def unseen
      where.not(id: seen_now.select(:eventable_id)).where.not(status: "descartado")
    end

    # The originals whose latest mark is a seen: a seen event with no unseen after it.
    def seen_now
      Event.joins("LEFT JOIN events later ON later.eventable_type = 'Original' AND later.eventable_id = events.eventable_id " \
        "AND later.action = 'original_unseen' AND later.id > events.id")
        .where(eventable_type: name, action: "original_seen", later: { id: nil }).select(:eventable_id)
    end
  end

  def seen?
    events.where(action: SEEN_ACTS).order(:id).last&.action == "original_seen"
  end

  def unseen? = !seen?

  def see(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:seen, :already_seen) if seen?
    track_event :seen, prov:, source:, occurred_on:
  end

  def unsee(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:unseen, :not_seen) unless seen?
    track_event :unseen, prov:, source:, occurred_on:
  end
end
