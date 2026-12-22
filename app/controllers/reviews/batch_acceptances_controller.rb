# Aceitar em lote (D-08; Brain 2's `review accept <codes…>`): proposals only, never a door, a question or a duplicate
# pair, and each one accepted alone, with its own `proposal_accepted` and its own approval. So the `confirm` gate is asked
# item by item (spec/02: a ticket approves one approvable): the owner's dialog lists what each acceptance does and
# carries one ticket per item, each binding its code, and each item's approval keeps its own ticket's nonce. An agent
# relaying the owner carries his literal yes once, for the batch, and each item records its approval `via: cli | mcp`.
#
# Per item, not all or nothing (spec/02): an item refused (a door, a closed task, a ticket expired or already used)
# leaves the queue as it was and takes nothing of the others, whose acceptances stand. Auto-sync, an agent without the
# owner's words, and a relayed answer that is not his yes are refused the whole batch, before anything is written.
class Reviews::BatchAcceptancesController < ApplicationController
  include ReviewWrites

  # The most items one batch takes: more than the queue shows the owner at once, and a body that stays small (pitfall 3).
  MAX_ITEMS = 50
  # The refused items the owner's toast names; it counts the rest.
  FAILED_NAMED = 3

  command "review.accept_batch", on: :create, kind: :owner_act, gate: :confirm, irreversible: true, ui: true,
    params: { codes: { type: :strings, max_items: MAX_ITEMS, max: 40, input: :list } }, example: { codes: %w[ PROP-0902 ] }

  before_action :set_codes

  def create
    if Current.voice == "owner" && tickets.empty?
      gate_page? ? show_batch_gate : raise(Brain::Error::GateRequired, t("gates.refusals.required", action: declared_command.name))
    else
      Approval.refuse_unless_literal(action: declared_command.name) if Current.voice == "relay"
      accept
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
      result = Proposal.accept_batch(@codes) { approve(it) }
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

    # Inside the item's own transaction, after its acceptance: the owner's ticket for this item, or the relayed yes, and
    # the approval of its event. A ticket that does not hold refuses this item alone.
    def approve(proposal)
      if Current.owner_voice?
        gate = gate_for(proposal.code)
        nonce = gate.admit(ticket: tickets[proposal.code])
        raise Brain::Error::GateRequired, t("gates.refusals.used", action: gate.name) if nonce && Approval.exists?(nonce:)

        Approval.grant(proposal.events.where(action: "proposal_accepted").order(:id).last, payload: gate.bound, command: gate.name, nonce:)
      end
    end

    # One item's gate: this command, at this address, for this code.
    def gate_for(code)
      Gate.new(declared_command, payload: { "code" => code }, destination: gate_destination)
    end

    # The owner's tickets, one per item, under the body's `gate` key; only his session carries them (Gateable#gate_answer).
    def tickets
      @tickets ||= begin
        answer = Current.presence == "owner" ? request.request_parameters.dig(Gateable::KEY, "tickets") : nil
        answer.is_a?(Hash) ? answer.select { |code, ticket| code.is_a?(String) && ticket.is_a?(String) } : {}
      end
    end

    # The gate's dialog over the owner's page: each item with what accepting it does, and one ticket per item.
    def show_batch_gate
      dialog = Gate::Dialog.new(gate_for(@codes.first), ticket: nil, tickets: @codes.index_with { gate_for(it).ticket },
        params: @checked_params, scope: nil, url: request.path, method: request.request_method, back: gate_back, preview: batch_preview)

      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.update("gate", partial: "gates/dialog", locals: { dialog: }), status: :unprocessable_entity }
        format.html { @gate = dialog; render "gates/show", status: :unprocessable_entity }
      end
    end

    # One line per item: what accepting the proposal does, or why it stays out of the batch (as Proposal.accept_batch
    # and Proposal#accept will refuse it).
    def batch_preview
      proposals = Proposal.includes(:target, :into).where(code: @codes.filter_map { Codes.parse(it) }).index_by(&:code)

      @codes.map { "#{it} · #{preview_line(proposals[Codes.parse(it)])}" }
    end

    def preview_line(proposal)
      if proposal.nil?
        t("reviews.batch_acceptances.create.preview.not_proposal")
      elsif proposal.door?
        t("proposals.batch.rejected_door")
      elsif proposal.needs_effort?
        t("proposals.batch.rejected_kind")
      elsif !proposal.pending?
        t("reviews.batch_acceptances.create.preview.not_open", status: proposal.status)
      elsif proposal.target_closed?
        t("reviews.batch_acceptances.create.preview.target_closed", target: proposal.target.code, status: proposal.target.status)
      else
        proposal.acceptance
      end
    end
end
