# The activity drawer (E-10, spec/04 §3), read-only: the newest entries, who did what and when, in plain words. The
# drawer loads them in a lazy Turbo Frame when it opens; opened on its own, the same list is a page.
class ActivitiesController < ApplicationController
  LIMIT = 300

  def show
    @events = Event.audible.includes(:undoes_event).order(created_at: :desc, id: :desc).limit(LIMIT).to_a
    # What each entry offers (Desfazer, desfeito, or why never), for the whole list at once (Event.undo_states).
    @undo_states = Event.undo_states(@events)
  end
end
