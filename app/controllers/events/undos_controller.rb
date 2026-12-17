# Desfazer (E-11, D-07): takes an event back through the inverse its model declared (Event#undo), from the toast, the
# drawer's entry, ⌘Z, or an agent's command. The toast sends the events its request recorded, newest first in the path
# and the earlier ones in `together`, so what one request did comes back whole, or not at all.
#
# Undo is not a class of its own: the inverse's class decides for whoever undoes (ADR-0003), so the command is a fact at
# the layer and an agent that reopens what it closed alone meets the gate there; an unattended run meets the same cell
# the inverse has for it.
class Events::UndosController < ApplicationController
  command "events.undo", on: :create, kind: :fact, inverse: "events.undo", ui: true,
    params: { reason: :string, prov: { type: :string, enum: Event::PROVENANCES }, source: :string, together: { type: :strings, max_items: Event::Undoable::TOGETHER_MAX } },
    example: {}

  def create
    # Both faces are judged by the schema (Commandable), so `together` holds at most TOGETHER_MAX strings and the texts
    # are capped before this runs (review pitfall 3).
    events = Event.find([ params[:event_id], *Array(params[:together]) ].uniq)

    begin
      @undone = Event.undo_together(events, reason: params[:reason].presence, **provenance)
    rescue Brain::Error, ActiveRecord::RecordNotFound => error
      # The JSON face answers in F-06's shape, with the action in it; the owner's page in a toast (L-07).
      raise if request.format.json?
      return redirect_back_or_to(root_path, status: :see_other, alert: refusal_line(error))
    end

    @what = events.sort_by(&:id).reverse.map { helpers.activity_what(it) }.to_sentence

    respond_to do |format|
      format.html { redirect_back_or_to root_path, status: :see_other, notice: t(".done", what: @what) }
      format.json
    end
  end

  private
    # The owner's words for what stopped the undo, never an error page or an action code: a refusal says why, and
    # anything else the inverse raised (a validation of its own, a record gone) says it could not be undone.
    def refusal_line(error)
      if error.is_a?(Event::Undoable::Refused)
        t(error.key, scope: "events.undos.refused", why: error.why)
      else
        t("events.undos.refused.failed")
      end
    end

    def provenance
      params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end

    # What its own undo offers is nothing: taking it back is the drawer's entry for it (a redo).
    def offer_undo?
      false
    end
end
