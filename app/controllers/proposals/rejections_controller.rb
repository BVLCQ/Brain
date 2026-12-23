# Rejeitar (x) a proposal (spec/02; Brain 2's `proposal reject`): the owner's act, with a reason, which is what keeps the
# same proposal from coming back without new evidence. The `reason` gate asks it in its dialog, with no prefill; the
# owner's undo reopens the proposal (Proposal#reopen, through Desfazer).
class Proposals::RejectionsController < ApplicationController
  include ReviewWrites

  command "proposals.reject", on: :create, kind: :owner_act, gate: :reason, inverse: "events.undo", ui: true,
    params: { reason: { type: :string, max: 2_000 } }, example: { reason: "o fornecedor já mandou o orçamento" }

  before_action :set_proposal

  def create
    @proposal.reject(reason: params[:reason])

    respond_with_review t("proposals.rejections.create.rejected", code: @proposal.code), { code: @proposal.code, status: @proposal.status, reason: @proposal.reason }
  end

  private
    def set_proposal
      @proposal = Proposal.includes(:target, :into).find_by!(code: Codes.parse(params[:proposal_id]))
    end

    def gate_preview
      [ Gate::Line.say("proposals.rejections.create.preview", code: Gate::Line.id(@proposal.code), summary: @proposal.summary_line) ]
    end
end
