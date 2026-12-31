# Aceitar (a) a proposal (D-08, spec/02; Brain 2's `proposal accept`): the owner's act, through the `confirm` gate. His
# page shows what accepting does, which is the gate inline: the open item carries its ticket, so its Aceitar acts at
# once, and a one-line row's opens the gate's dialog. `how` is how a task closed (`fechar-acao`, the summary when it is
# left blank) and `effort` the new effort (`reestimar`), so their forms always go through the dialog, which shows them.
#
# A door (a `framework` proposal, whose acceptance opens an issue in public) is never accepted through `confirm`: it is
# approved on its exact payload, at its door (spec/04 §5), so this refuses it, and its item shows only "Ver conteúdo".
class Proposals::AcceptancesController < ApplicationController
  include ReviewWrites

  command "proposals.accept", on: :create, kind: :owner_act, gate: :confirm, irreversible: true, ui: true,
    params: { how: { type: :string, max: 2_000 }, effort: { type: :string, max: 100 } }, example: { effort: "2h" }

  before_action :set_proposal, :refuse_door, :refuse_by_limit, :refuse_without_effort

  def create
    @proposal.accept(how: params[:how].presence, effort: params[:effort].presence)

    respond_with_review t("proposals.acceptances.create.accepted", code: @proposal.code), { code: @proposal.code, status: @proposal.status, effect: @proposal.effect }
  end

  private
    def set_proposal
      @proposal = Proposal.includes(:target, :into).find_by!(code: Codes.parse(params[:proposal_id]))
    end

    # Before the gate: the dialog never offers what cannot be done.
    def refuse_door
      raise Brain::Error::Validation.new(t("proposals.acceptances.create.door", code: @proposal.code), field: "proposal") if @proposal.door?
    end

    # Nor is an agent sent for his literal ok to what he does not let one bring (D-14).
    def refuse_by_limit = @proposal.authorize_relayed_yes

    # A reestimate is accepted with its new effort (Brain 2's proposal.accept form requires it): without one, accepting
    # would record an acceptance that changes nothing and cannot be reopened.
    def refuse_without_effort
      if @proposal.needs_effort? && params[:effort].blank?
        raise Brain::Error::Validation.new(t("proposals.acceptances.create.effort_required", code: @proposal.code), field: "effort")
      end
    end

    # What accepting it writes and settles, beside what the form adds (Proposal::Acceptance).
    def gate_plan
      @proposal.acceptance_plan(how: params[:how].presence, effort: params[:effort].presence)
    end

    # What the gate's dialog shows: what accepting it does, and what the form adds to it.
    def gate_preview
      effect, *rest = super

      [ Gate::Line.say("proposals.acceptances.create.preview.effect", effect:), *rest,
        (Gate::Line.say("proposals.acceptances.create.preview.effort", effort: params[:effort]) if params[:effort].present?) ].compact
    end
end
