# A deliverable's state (P3-09, K-01; Brain 2's `plan deliverable <id> --status`): not started, in progress, done on a
# day, or cancelled, which takes it out of the progress. A fact, not a structural change: anyone records it, an agent
# naming its source, unattended runs included. Marcar feito (d) on the chosen deliverable sets it done today, and
# Reabrir (d) back in progress; Estado (s) is the form with every state, the day it was done and its evidence.
#
# An agent may name the hard signal a done rests on (`signal`, P4-09: a merged PR), recorded with the mark in one
# transaction, so the mark is listed in "O que o agente fez sozinho" with its undo (D-03).
class Deliverables::StatesController < ApplicationController
  include Formable, PlanningPage

  command "plan.set_deliverable", on: :update, kind: :fact, owner_word: :guarded, scope: :deliverable, ui: true, inverse: "events.undo",
    params: {
      state: { type: :string, required: true, enum: Deliverable::STATES, input: :select },
      on: { type: :string, input: :due, max: 100 },
      evidence: { type: :string, max: 500 }
    }.merge(Evidence::PARAMS, Brain::Commands::Declaration::PROVENANCE),
    example: { state: "feito", evidence: "SRC-0901", source: "SRC-0901", prov: "doc" }

  def edit
    show_form state_form
  end

  def update
    given = submitted(:update)
    before = deliverable.snapshot
    signal = Evidence.signal_in(given)
    # A done mark that changes nothing records nothing, its signal included: an hourly Auto-sync sees the same merged PR again.
    signal = nil if given[:state] == "feito" && deliverable.marked?("feito", on: given[:on].presence)
    Evidence.recording(signal, **provenance) do |recorded|
      deliverable.mark(given[:state], on: given[:on].presence, evidence: given[:evidence], signal: recorded, **provenance)
    end
    summary = t(before == deliverable.snapshot ? "planning.writes.unchanged" : "planning.writes.marked", code: deliverable.code,
      state: t(deliverable.state, scope: "agent_text.statuses"))

    respond_to do |format|
      format.html { redirect_to Nav.record_path(deliverable.code), status: :see_other, notice: summary }
      format.json { render "deliverables/show", layout: "command", locals: { deliverable:, summary: } }
    end
  end

  private
    def deliverable
      @deliverable ||= Deliverable.find_by_code!(params[:deliverable_id])
    end

    def render_page(status)
      load_planning(deliverable: deliverable.code)
      render "planning/show", status:
    end

    def state_form(values: {})
      original = { "state" => deliverable.state, "on" => deliverable.done_on&.iso8601 }

      form_for(:update, url: deliverable_state_path(deliverable), method: :patch, values: original.merge(values.stringify_keys),
        back: Nav.record_path(deliverable.code), title_values: { code: deliverable.code })
    end

    def refused_form(error)
      state_form(values: submitted(:update)).refused(error)
    end
end
