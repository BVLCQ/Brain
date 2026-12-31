# Desfazer (E-11, D-07): takes an event back through the inverse its model declared (Event#undo), from the toast, the
# drawer's entry, ⌘Z, or an agent's command. The toast sends the events its request recorded, newest first in the path
# and the earlier ones in `together`, so what one request did comes back whole, or not at all.
#
# Undo is not a class of its own: the inverse's class decides for whoever undoes (ADR-0003), so the command is a fact at
# the layer and an agent that reopens what it closed alone meets the gate there; an unattended run meets the same cell
# the inverse has for it.
class Events::UndosController < ApplicationController
  command "events.undo", on: :create, kind: :fact, phone: %i[ together ], owner_word: :guarded, inverse: "events.undo", ui: true,
    params: { reason: :string, prov: { type: :string, enum: Event::PROVENANCES }, source: { type: :string, code: true }, together: { type: :strings, code: true, max_items: Event::Undoable::TOGETHER_MAX } },
    example: {}

  def create
    # Both faces are judged by the schema (Commandable), so `together` holds at most TOGETHER_MAX strings and the texts
    # are capped before this runs (review pitfall 3).
    events = Event.find([ params[:event_id], *Array(params[:together]) ].uniq)

    begin
      @undone = Event.undo_together(events, reason: params[:reason].presence, **provenance)
    rescue Event::Undoable::Halfway => error
      raise if request.format.json?
      return report_halfway(error)
    rescue Brain::Error, ActiveRecord::RecordNotFound => error
      # The JSON face answers in F-06's shape, with the action in it; the owner's page in a toast (L-07).
      raise if request.format.json? || Current.from_a_phone? && error.is_a?(Brain::Error::ForbiddenPresence)
      return redirect_back_or_to(root_path, status: :see_other, alert: refusal_line(error))
    end

    @not_returned = Original.not_returned(@undone)
    @still_allowed = Harness.still_allowed(@undone).to_sentence.presence
    @aside_left = t("configurations.agent_connections.aside_left") if Harness.aside_after?(@undone)
    @of_another = t("configurations.agent_connections.files_of_another") if Harness.left_to_another?(@undone)
    @his_left = t("configurations.agent_connections.his_left") if Harness.left_as_his?(@undone)
    @folders_aside = Extension::Shelf.asides_of(@undone).map { Extension::Shelf.written(it) }.to_sentence.presence
    @what = events.sort_by(&:id).reverse.map { helpers.activity_what(it) }.to_sentence

    respond_to do |format|
      format.html { @not_returned.any? ? report_not_returned : redirect_to(landing_path(events), status: :see_other, (@still_allowed || @of_another || @aside_left || @folders_aside ? :alert : :notice) => undone_line) }
      format.json
    end
  end

  helper_method def undone_line
    # What goes out through a door is asked of his agent, and is not done yet.
    return t("events.undos.create.on_its_way", what: @what) if @undone.any? { it.declared_act&.kind == "door" }

    said = @still_allowed ? t("events.undos.create.still_allowed", what: @what, agent: @still_allowed) : t("events.undos.create.done", what: @what)
    [ said, @of_another, @his_left, @aside_left, (t("configurations.extension_stores.set_aside", path: @folders_aside) if @folders_aside) ].compact.join(" ")
  end

  private
    # Where he pressed, unless it is the page of a record that the undo took away (a win just registered): then the list it was in.
    def landing_path(events)
      page = url_from(request.referer) or return root_path
      gone = events.select { it.code && it.eventable_id && it.reload_eventable.nil? }.map(&:code)
      gone.include?(File.basename(URI(page).path)) ? File.dirname(URI(page).path) : page
    end

    # A move taken back whose files could not all go to their places (P3-12c): the toast says how many and which
    # originals have their copies, and Documentos names each one, with why.
    def report_not_returned
      flash[:drop_report] = Original::Drop::Report.keep("not_returned" => { "count" => @not_returned.size, "items" => @not_returned })
      redirect_to documents_path, status: :see_other,
        notice: t("events.undos.create.not_returned", count: @not_returned.size, codes: @not_returned.pluck("code").to_sentence)
    end

    # An undo that stopped after some files were back: how many, in the toast, and each one of them, on Documentos.
    def report_halfway(error)
      lists = { "returned" => error.returned, "not_returned" => error.left }.reject { |_, items| items.empty? }
      flash[:drop_report] = Original::Drop::Report.keep(lists.transform_values { { "count" => it.size, "items" => it } })
      counts = { returned: t("events.undos.create.returned", count: error.returned.size), left: t("events.undos.create.left", count: error.left.size) }
      redirect_to documents_path, status: :see_other, alert: t(error.key, scope: "events.undos.refused", **counts)
    end

    # The owner's words for what stopped the undo, never an error page or an action code: a refusal says why, and
    # anything else the inverse raised (a validation of its own, a record gone) says it could not be undone.
    def refusal_line(error)
      if error.is_a?(Event::Undoable::Refused)
        changes = error.changes.map { helpers.activity_line(it) }
        changes << t("events.undos.refused.more", count: error.more) if error.more.positive?
        t(error.key, scope: "events.undos.refused", why: error.why, code: error.record, changes: changes.join("; "))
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
