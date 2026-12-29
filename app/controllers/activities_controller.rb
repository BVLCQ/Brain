# The activity drawer (E-10, spec/04 §3): the newest entries, who did what and when, in plain words, each with its record
# and, for an autonomous change, the hard signal it rested on. The drawer loads them in a lazy Turbo Frame when it
# opens; opened on its own, the same list is a page.
class ActivitiesController < ApplicationController
  LIMIT = 300

  def show
    @events = Event.audible.includes(:undoes_event, :device).order(created_at: :desc, id: :desc).limit(LIMIT).to_a
    # What each entry offers (Desfazer, desfeito, or why never), for the whole list at once (Event.undo_states).
    @undo_states = Event.undo_states(@events)
    # The hard signal of each autonomous change among them, in one read (spec/04 §3: "· evidência: …").
    @evidences = Evidence.where(id: @events.filter_map { it.particulars["evidence_id"] }).index_by(&:id)
  end
end
