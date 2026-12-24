# "O que o agente fez sozinho" (D-03, spec/04 §4; the owner's pick A of `sozinho`): today's autonomous changes, those an
# agent or an Auto-sync run made alone on a hard signal (Event.done_alone, in the machine's zone), each with its evidence,
# its provenance and Desfazer, and the rich closure (D-02) of the one the owner picked below the table — a task's close, or
# a deliverable's rich done mark (P4-09 part B). Read-only: its Desfazer is the drawer's (`events.undo`), with the same
# answer for each entry (Event.undo_states). When a shipped signal source is off, the page says that signal stopped
# arriving (#292).
class Activities::DoneAloneController < ApplicationController
  # The pick's signal sources that an extension brings (docs/prototipo/telas/revisao.js, SINAIS). A source with no
  # extension (the tracker card, the owner's word) never appears here. Google joins the notice once that extension ships.
  SIGNAL_SOURCES = %w[ git_repos google ].freeze

  def show
    @events = Event.done_alone.to_a
    @undo_states = Event.undo_states(@events)
    @evidences = Evidence.includes(:original).where(id: @events.filter_map { it.particulars["evidence_id"] }).index_by(&:id)
    @event = @events.find { it.id.to_s == params[:evento] } || @events.first
    @win = closure_win if @event&.eventable_type == "Task" && @event.action.task_closed?
    @win = @event.particulars["win"].then { |code| Win.find_by(code:) } if @event&.eventable_type == "Deliverable" && @event.action.deliverable_marked?
    @signal_sources_off = signal_sources_off
  end

  private
    # A shipped signal source that is not on: its signal stopped arriving, so what it would close becomes a proposal.
    def signal_sources_off
      on = Extension.on.where(name: SIGNAL_SOURCES).pluck(:name)
      SIGNAL_SOURCES.select { Brain::Extensions.registry.manifest(it) && on.exclude?(it) }
    end

    # The win the closure came to: the one a rich close names (P4-09) while that win exists, else the task's first
    # recorded at or after this close, and before the task was closed or reopened again; a win from an earlier close is
    # not this one's.
    def closure_win
      named_win || later_win
    end

    def named_win
      Win.find_by(code: @event.particulars["win"]) if @event.particulars["win"]
    end

    def later_win
      next_change = Event.where(eventable_type: "Task", eventable_id: @event.eventable_id, action: %w[ task_closed task_reopened ])
        .where(id: (@event.id + 1)..).minimum(:created_at)

      span = next_change ? (@event.created_at...next_change) : (@event.created_at..)
      Win.where(ref_type: "Task", ref_id: @event.eventable_id, created_at: span).order(:created_at, :id).first
    end
end
