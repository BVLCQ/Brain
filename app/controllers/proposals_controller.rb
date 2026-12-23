# A proposal's page in Revisão (spec/04 §4–5), at its code in any accepted form (Nav.record_path): the queue's anatomy
# with its gate and, while it is open, its decision (P3-08: Proposals::AcceptancesController, RejectionsController), every
# field, and its history from the events, whatever its status.
#
# `proposals.propose` (the `create` face) is where an agent that may not act goes instead (ADR-0003: a guess, or what only
# the owner changes back, D-11): it opens the proposal, or finds the open one that already asks the same.
class ProposalsController < ApplicationController
  command "proposals.propose", on: :create, kind: :fact, agent_only: true, inverse: "events.undo", ui: false,
    params: {
      kind: { type: :string, required: true, enum: Proposal::PROPOSABLE }, summary: { type: :string, required: true, max: 500 },
      target: { type: :string, max: 40 }, into: { type: :string, max: 40 }, evidence: { type: :string, max: 2_000 },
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
    asked = params.permit(:kind, :summary, :target, :into).to_h.symbolize_keys.compact_blank
    standing = Proposal.standing(**asked)
    @proposal = standing || Proposal.propose(**asked, evidence: params[:evidence].presence, **params.permit(:prov, :source).to_h.symbolize_keys.compact_blank)
    @newly_proposed = standing.nil?

    render :create, layout: "command", status: (@newly_proposed ? :created : :ok)
  end
end
