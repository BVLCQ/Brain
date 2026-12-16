# The activity drawer (E-10, spec/04 §3), read-only: the newest entries, who did what and when, in plain words. The
# drawer loads them in a lazy Turbo Frame when it opens; opened on its own, the same list is a page.
class ActivitiesController < ApplicationController
  LIMIT = 300

  def show
    @events = Event.order(created_at: :desc, id: :desc).limit(LIMIT).to_a
  end
end
