# A proposal's page in Revisão (spec/04 §4–5), at its code in any accepted form (Nav.record_path): the queue's anatomy
# with its gate and, while it is open, its decision (P3-08: Proposals::AcceptancesController, RejectionsController), every
# field, and its history from the events, whatever its status.
#
# `proposals.propose` (the `create` face) is where an agent that may not act goes instead (ADR-0003: a guess, or what only
# the owner changes back, D-11): it opens the proposal, or adds what it says anew to the open one that asks the same.
class ProposalsController < ApplicationController
  phone_pages :show

  command "proposals.propose", on: :create, kind: :fact, owner_word: :guarded, agent_only: true, inverse: "events.undo", ui: false,
    params: {
      kind: { type: :string, required: true, enum: Proposal::PROPOSABLE }, summary: { type: :string, max: 500 },
      target: { type: :string, max: 40 }, into: { type: :string, max: 40 }, evidence: { type: :string, max: 2_000 },
      event: { type: :integer }, field: { type: :string, max: 40 }, value: { type: :string, max: Proposal::Change::LIMIT },
      **Brain::Commands::Declaration::PROVENANCE
    },
    example: { kind: "fechar-acao", target: "TASK-0901", summary: "O forno a lenha já foi conferido?", evidence: "Heitor-demo mandou a foto da chaminé limpa em 14/12",
      prov: "observado", source: "SRC-0904" }

  def show
    @proposal = Proposal.includes(:target, :into).find_by!(code: Codes.parse(params[:id]))
    @entry = ReviewQueue.new.entries([ @proposal.review_item ]).sole
    @events = @proposal.events.order(:id).to_a
  end

  def create
    @proposal, @outcome = Proposal.ask(**params.permit(:kind, :summary, :target, :into, :evidence, :event, :field, :value, :prov, :source).to_h.symbolize_keys.compact_blank)

    render :create, layout: "command", status: (@outcome == :proposed ? :created : :ok)
  end
end
