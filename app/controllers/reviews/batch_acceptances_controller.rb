# Aceitar em lote (D-08; Brain 2's `review accept <codes…>`): proposals only, never a door, a question or a duplicate
# pair, and each one accepted alone, with its own `proposal_accepted` and its own approval. So the `confirm` gate is asked
# item by item (spec/02: a ticket approves one approvable): the owner's dialog lists what each acceptance does and
# carries one ticket per item, each binding its code, and each item's approval keeps its own ticket's nonce. An agent
# relaying the owner carries his literal yes once, for the batch, and each item records its approval `via: cli | mcp`.
#
# Per item, not all or nothing (spec/02): an item refused (a door, a closed task, a ticket expired or already used)
# leaves the queue as it was and takes nothing of the others, whose acceptances stand. But when what the dialog said of
# any item changed since it opened, he approved another batch: the dialog comes back whole, names what changed, and
# nothing is accepted (#102). An item another one of the same batch changes under it is left out alone. Auto-sync, an
# agent without the owner's words, and a relayed answer that is not his yes are refused the whole batch, before anything
# is written.
class Reviews::BatchAcceptancesController < ApplicationController
  include ReviewWrites

  # The most items one batch takes: more than the queue shows the owner at once, and a body that stays small (pitfall 3).
  MAX_ITEMS = 50
  # The refused items the owner's toast names; it counts the rest.
  FAILED_NAMED = 3
  # An item as the dialog has it: its lines, what its ticket binds of them, and the proposals accepting it settles. One
  # value, so they never differ.
  Item = Data.define(:code, :lines, :bound, :settles) do
    def self.out(code, reason, bound: reason) = new(code:, lines: [ reason ], bound:, settles: nil)
    def in_batch? = !settles.nil?
  end

  command "review.accept_batch", on: :create, kind: :owner_act, gate: :confirm, irreversible: true, ui: true,
    params: { codes: { type: :strings, code: true, max_items: MAX_ITEMS, max: 40, input: :list } }, example: { codes: %w[ PROP-0902 ] }

  before_action :set_codes

  def create
    if Current.voice == "owner" && tickets.empty?
      ask_again(t("gates.refusals.required", action: declared_command.name))
    else
      Approval.refuse_unless_literal(action: declared_command.name) if Current.voice == "relay"
      result, changed = holding_the_write { (changed = changed_since_shown).any? ? [ nil, changed ] : [ accept ] }
      result ? respond_with_result(result) : ask_again(t("reviews.batch_acceptances.create.changed", action: declared_command.name, items: changed.to_sentence), shown: true)
    end
  end

  private
    # The batch asks its gate item by item, here, in place of Gateable's one ticket for the request.
    def gated_command?
      false
    end

    # An empty batch accepts nothing: it is refused before anything else, so no empty list ever reaches a gate. A code in
    # any accepted form is read in its own (`prop-901` is PROP-0901), so each item's ticket binds the code it approves.
    def set_codes
      @codes = Array(params[:codes]).map { it.to_s.strip }.compact_blank.map { Codes.parse(it) || it }.uniq
      raise Brain::Error::Usage.new(t("reviews.batch_acceptances.create.none"), field: "codes") if @codes.empty?
    end

    def accept
      @open = Proposal.pending.where(code: @codes).pluck(:code)
      Proposal.accept_batch(@codes) { |proposal, &acceptance| approve(proposal, &acceptance) }
    end

    # The items whose ticket was for something else than what stands now, read in the transaction that accepts them.
    def changed_since_shown
      Current.voice == "owner" ? @codes.select { tickets[it] && gate_for(items[it]).changed?(tickets[it]) } : []
    end

    # The owner's page takes the dialog, saying why when it was open already; his JSON face, the refusal.
    def ask_again(message, shown: false)
      refusal = Brain::Error::GateRequired.new(message)
      gate_page? ? show_batch_gate(refusal: (refusal if shown)) : raise(refusal)
    end

    def respond_with_result(result)
      accepted, failed = result.accepted.map(&:code), result.failed.map { it.merge(error: owner_words(it[:error])) }

      respond_to do |format|
        format.html do
          flash[:alert] = failed_summary(failed) if failed.any?
          redirect_to back_where_he_acted, status: :see_other, notice: (t("reviews.batch_acceptances.create.accepted", count: accepted.size, codes: accepted.to_sentence) if accepted.any?)
        end
        format.json { render json: { ok: true, data: { accepted:, failed: }, summary: t("reviews.batch_acceptances.create.summary", accepted: accepted.size, failed: failed.size) } }
      end
    end

    # The toast's words for the refused items: how many, and the first few with why. The session is a cookie, which a
    # whole batch of refusals would overflow (a batch's tickets all expire together); the JSON face lists every one.
    def failed_summary(failed)
      named = failed.first(FAILED_NAMED).map { "#{it[:code]} (#{it[:error]})" }.join("; ")
      rest = failed.size - FAILED_NAMED

      t("reviews.batch_acceptances.create.failed", count: failed.size,
        items: rest.positive? ? t("reviews.batch_acceptances.create.failed_more", items: named, count: rest) : named)
    end

    # Inside the item's own transaction, around its acceptance: the owner's ticket for this item as it stands now, or the
    # relayed yes, then the act, then the approval of its event. A ticket that does not hold refuses this item alone.
    def approve(proposal)
      if Current.owner_voice?
        refuse_settled(proposal)
        gate = gate_for(item_of(proposal.code, proposal))
        nonce = gate.admit(ticket: tickets[proposal.code])
        raise Brain::Error::GateRequired, t("gates.refusals.used", action: gate.name) if nonce && Approval.exists?(nonce:)
        yield

        Approval.grant(proposal.events.where(action: "proposal_accepted").order(:id).last, payload: gate.bound, command: gate.name, nonce:)
      end
    end

    # Open when the batch began, and settled since by an item before it: nobody can approve it again.
    def refuse_settled(proposal)
      if proposal.code.in?(@open) && !proposal.pending?
        settled = proposal.events.where(action: "proposal_superseded").maximum(:id)
        by = Event.where(action: "proposal_accepted", id: ...settled).order(:id).last.code
        raise Brain::Error::Validation, t("reviews.batch_acceptances.create.settled", by:, status: proposal.status)
      end
    end

    # One item's gate: this command, at this address, for this code and all the dialog says of it.
    def gate_for(item)
      Gate.new(declared_command, payload: { "code" => item.code, "plan" => item.bound }, destination: gate_destination)
    end

    # The items as they stood when the request first asked, each as the batch will find it at its turn, in the codes' order:
    # those before it, and what they settle, are decided, and one that an item before it settles stays out.
    def items
      @items ||= begin
        found = Proposal.includes(:target, :into).where(code: @codes).index_by(&:code)
        deciding, settled = [], {}

        @codes.index_with do |code|
          if settled[code]
            Item.out(code, Gate::Line.say("reviews.batch_acceptances.create.preview.settled", by: Gate::Line.id(settled[code])))
          else
            item_of(code, found[code], deciding:).tap do |item|
              deciding.push(code, *item.settles) if item.in_batch?
              item.settles&.each { settled[it] = code }
            end
          end
        end
      end
    end

    # What accepting the item writes (Proposal::Acceptance), or, for one that stays out, why, as Proposal.accept_batch and
    # Proposal#accept will refuse it.
    def item_of(code, proposal, deciding: [])
      if (reason = left_out(proposal))
        Item.out(code, reason)
      else
        plan = proposal.acceptance_plan(deciding:)
        Item.new(code:, lines: plan.lines, bound: plan.to_h, settles: plan.settles)
      end
    rescue Brain::Error::Validation => error
      Item.out(code, Gate::Line.theirs(owner_words(error.message)), bound: error.message)
    end

    # The owner's tickets, one per item, under the body's `gate` key; only his session carries them (Gateable#gate_answer).
    def tickets
      @tickets ||= begin
        answer = Current.presence == "owner" ? request.request_parameters.dig(Gateable::KEY, "tickets") : nil
        answer.is_a?(Hash) ? answer.select { |code, ticket| code.is_a?(String) && ticket.is_a?(String) } : {}
      end
    end

    # The gate's dialog over the owner's page: each item with what accepting it does, and one ticket per item.
    def show_batch_gate(refusal: nil)
      dialog = Gate::Dialog.new(gate_for(items[@codes.first]), ticket: nil, tickets: items.transform_values { gate_for(it).ticket },
        params: @checked_params, scope: nil, url: request.path, method: request.request_method, back: gate_back, preview: batch_preview, refusal:)

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.update("gate", partial: "gates/dialog", locals: { dialog: }), status: :unprocessable_entity }
        format.html { @gate = dialog; render "gates/show", status: :unprocessable_entity }
      end
    end

    # Each item with what accepting it writes, a merge's lines under it.
    def batch_preview
      items.each_value.flat_map do |item|
        first, *rest = item.lines
        [ Gate::Line.join([ Gate::Line.id(item.code), first ], " · "), *rest.map(&:under) ]
      end
    end

    def left_out(proposal)
      if proposal.nil?
        Gate::Line.say("reviews.batch_acceptances.create.preview.not_proposal")
      elsif proposal.door?
        Gate::Line.say("proposals.batch.rejected_door")
      elsif proposal.needs_effort?
        Gate::Line.say("proposals.batch.rejected_kind")
      elsif !proposal.pending?
        Gate::Line.say("reviews.batch_acceptances.create.preview.not_open", status: Gate::Line.id(proposal.status))
      elsif proposal.target_closed?
        Gate::Line.say("reviews.batch_acceptances.create.preview.target_closed", target: Gate::Line.id(proposal.target.code), status: Gate::Line.id(proposal.target.status))
      end
    end
end
