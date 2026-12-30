# The gate of a command (spec/04 §5, P3-04), the command layer's last check: Commandable has judged the token, the voice
# and the params, and this asks for the owner's yes the command declares (`gate:`) before the action runs.
#
# The owner's page posts the command as it always does. Without the gate's answer, or with one that no longer holds (a
# ticket expired, already used, or for a payload that changed since), it answers with the gate's dialog over the page:
# a fresh ticket, and the command's params carried along, which the dialog posts back with the answer. The action then
# runs in one transaction with the approval it took (`via: ui`), bound to what ran and keeping the ticket's nonce, so a
# ticket approves once: a replay, or a second submit racing the first, writes nothing. An agent relaying the owner
# answers in the body (his quote, the reason) and records the same approval `via: cli | mcp`; anyone else never
# approves (Gate).
#
# From a phone the gate is only the look before the act: what he presses is bound by the ticket, and no approval is kept, since a phone
# gives none (ADR-0035 item 9).
#
# The approval approves the act's event, the first one the action recorded: every change records one (one writer), so
# an action that recorded nothing changed nothing, and nothing was approved.
#
# A controller may say what the dialog binds and shows, for a command whose payload is not its params (a door's):
#   gate_plan         for a command that writes, or settles, more than its params say: the plan of it, worked out once and
#                     written nowhere, whose `lines` the dialog prints and whose `to_h` the ticket binds (#60, #102:
#                     Task::Merge, or a Gate::Plan). GatesTest makes every gated command say which it is
#   gate_payload      what will run (default: the checked params, but the reason the gate asks, and the plan)
#   gate_destination  where it goes (default: the method and the path, which names the record)
#   gate_preview      the lines the dialog shows of it (default: one per param, named as its form names it, with no before
#                     and after: a `structural` command, P3-09, overrides it with the diff of what it changes)
#   gate_words        the act, when it asks and its button, where the command's own words are false for one of its records
#   gate_warning      what this very payload loses that most do not, which the dialog says over those lines
#   prepare_gated_act what must be ready before the transaction takes SQLite's one write lock (default: nothing). It
#                     decides nothing: the gate asks inside the transaction, on a payload worked out there. A move, whose
#                     files take long to copy, asks a gate of its own first, only to know whether to copy (P3-12c)
#   answer_gated_act  the answer, for an act whose outcome is known only after its commit (default: the action's own)
#
# A door (Phase 6) overrides `gate_payload` and `gate_destination` with its draft, and its action only records the draft
# and starts its run after commit, so nothing leaves inside the act the approval binds.
#
# The precondition every gated `owner_act` action keeps: the gate takes no approval for an agent alone and lets it through
# to the act, so the action must record an owner-act verb (which Eventable#track_event refuses to an agent alone), or narrow
# who may act by its own class before it writes, as `runs.cancel` does (Run#cancel). An action that recorded only facts
# would let an agent alone through with no approval. GatesTest names the exact refusal each one gives (`alone:`).
module Gateable
  # The gate's answer, beside the command's params and never judged by its schema: the owner's ticket and typed word.
  KEY = "gate"

  private
    # Everything the act rests on is read in the transaction that holds it (ApplicationController's `around_action`, after
    # the shell and before a controller's own callbacks): the record a `before_action` loads, the payload the ticket is
    # compared with and the act see one state of the database (#102). A controller whose callbacks load nothing may skip it,
    # to do something long before its act takes SQLite's one write lock.
    #
    # The owner's call with no ticket only opens the dialog, so it takes no transaction: a long writer may hold the lock,
    # and a dialog waits for nobody.
    def hold_gate(&)
      gate_answered? ? holding_the_write(&) : yield
    end

    def gate_answered?
      !Current.owner_himself? || gate_answer[:ticket].present?
    end

    # A writing transaction (IMMEDIATE), reading from the database what the request may have read before it.
    def holding_the_write(**options, &)
      ApplicationRecord.connection.clear_query_cache
      ApplicationRecord.transaction(**options, &)
    end

    # The gate stands between the callbacks and the action itself, and the act it lets through is the action alone.
    def send_action(method_name, *args)
      if gated_command?
        through_gate { super(method_name, *args) }
      else
        super
      end
    end

    def gated_command?
      gate_declaration.present? && gate_declaration.gate != "none" && !query_only?
    end

    # What declares the gate, and the reason it was answered with: the command's. A page's own write, which is no command and
    # so no agent's, says its own, with its `carried_params` (Setup::TreesController), and the rest of the gate is this one.
    def gate_declaration = declared_command
    def gate_reason = @checked_params["reason"]

    def through_gate(&action)
      gate = nil
      prepare_gated_act

      gate_transaction do
        gate = Gate.new(gate_declaration, payload: gate_payload, destination: gate_destination)
        nonce = admit(gate)
        @gate_admitted = true
        act_through(gate, nonce, &action)
      end
      answer_gated_act
    rescue Brain::Error::GateRequired => refusal
      # A refusal from before there was a gate (the payload's own) has no dialog to come back with.
      raise if gate.nil? || @gate_admitted || !gate_page?

      show_gate gate, refusal: (refusal if gate_answer[:ticket])
    end

    # The act's own, inside the one `hold_gate` opened: what a refusal rolls back is gone before anyone answers it, even a
    # controller's callback that rescues it. With no answer there is no act, and nothing to roll back: the database
    # refuses any write, such as one of an extension's `plan`, which would stay.
    def gate_transaction(&)
      gate_answered? ? holding_the_write(requires_new: true, &) : ActiveRecord::Base.while_preventing_writes(&)
    end

    # Inside the transaction that will hold the act, so a ticket whose first submit has just committed is seen as used:
    # SQLite runs one writing transaction at a time (IMMEDIATE), and the unique index stands behind this.
    def admit(gate)
      gate.admit(**gate_answer).tap do |nonce|
        raise Brain::Error::GateRequired, I18n.t("gates.refusals.used", action: gate.name) if nonce && Approval.exists?(nonce:)
      end
    end

    def act_through(gate, nonce)
      first = Current.recorded_event_ids.size
      yield

      if Current.owner_voice? && Current.voice != "phone" && (event_id = Current.recorded_event_ids[first])
        approve gate, Event.find(event_id), nonce
      end
    end

    # A ticket another submit has just used is refused by the grant (the unique nonce), after the action had answered: the
    # act rolls back with it, and the gate opens again in place of that answer.
    def approve(gate, event, nonce)
      Approval.grant(event, payload: gate.bound, command: gate.name, nonce:)
    rescue Brain::Error::GateRequired
      discard_response
      @gate_admitted = false
      raise
    end

    # What the request answers the gate with: the owner's ticket and typed word, and the reason, a param of the command.
    # Only the owner's session carries a ticket; a token's `gate` is dropped, as a quote without `relay` is.
    def gate_answer
      answer = Current.presence == "owner" ? request.request_parameters[KEY] : nil
      answer = {} unless answer.is_a?(Hash)

      { ticket: answer["ticket"].presence, typed: answer["typed"], reason: gate_reason }
    end

    def gate_plan
      nil
    end

    # Worked out once a request, so the lines and the ticket are of one value.
    def planned
      @planned ||= gate_plan
    end

    def gate_payload
      planned ? carried_params.merge("plan" => planned.to_h) : carried_params
    end

    # The params the dialog shows and carries: all but the reason of a gate that asks one, which is its answer.
    def carried_params
      Gate::REASONED.include?(gate_declaration.gate) ? @checked_params.except("reason") : @checked_params
    end

    # The method and the path, whichever face asks: `/x.json` and `/x` are one destination.
    def gate_destination
      "#{request.request_method} #{request.path.delete_suffix(".#{params[:format]}")}"
    end

    # The plan's lines; with no plan, none: the dialog shows one line per param, each named as the command's form names it.
    def gate_preview
      planned&.lines
    end

    # The act, when it asks and its button, for a command whose own words are false for one of its records (`act:`, `when_text:`, `submit:`).
    def gate_words
      {}
    end

    # What the owner has to know before he accepts, that this very payload loses and most do not (default: nothing).
    def gate_warning
      nil
    end

    def prepare_gated_act
    end

    def answer_gated_act
    end

    # The owner's page answers the gate with its dialog; his JSON face, and anyone else's call, with the refusal.
    def gate_page?
      Current.presence == "owner" && form_post?
    end

    def show_gate(gate, refusal: nil)
      @gate = Gate::Dialog.new(gate, ticket: gate.ticket, params: carried_params, scope: gate_declaration.scope,
        url: request.path, method: request.request_method, back: gate_back, preview: gate_preview, warning: gate_warning, refusal:, **gate_words)

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.update("gate", partial: "gates/dialog", locals: { dialog: @gate }), status: :unprocessable_entity }
        format.html { show_gate_page }
      end
    end

    # The dialog when the page that asked was not a Turbo one.
    def show_gate_page
      render "gates/show", status: :unprocessable_entity
    end

    # Back where the owner acted: the page underneath, when it is one of Brain's.
    def gate_back
      url_from(request.referer).presence || root_path
    end

    # The action had answered, but its act rolled back with the approval it could not take: that answer is not the
    # answer any more. Assigning a nil body leaves the one already set (ActionController::Metal), so it is cleared here.
    def discard_response
      @_response_body = nil
      response.reset_body!
      response.status = 200
      response.delete_header("Content-Type")
      response.delete_header("Location")
      flash.clear
    end
end
