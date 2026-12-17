# Fechar (f) on a goal's page (P3-09, D-04): the goal's status becomes `finalizado`, behind the structural gate, which
# shows the diff and asks a reason (StructuralChange). Its undo is the revision back to the status it had.
class Goals::ClosuresController < ApplicationController
  include StructuralChange

  command "plan.close_goal", on: :create, kind: :owner_act, gate: :structural, scope: :goal, ui: true, inverse: "events.undo",
    params: GoalsController::STRUCTURAL, example: { reason: "a reforma acabou e a loja reabriu" }

  structural :create, event: "goal_revised"

  def create
    goal.revise(status: "finalizado", reason: params.dig(:goal, :reason), evidence: params.dig(:goal, :evidence))

    respond_to do |format|
      format.html { redirect_to goal_path(goal), status: :see_other, notice: t("planning.writes.closed", code: goal.code) }
      format.json { render "planning/node", layout: "command", locals: { node: goal, summary: t("planning.writes.closed", code: goal.code) } }
    end
  end

  private
    def goal
      @goal ||= Goal.find_by_code!(params[:goal_id])
    end

    def structural_node = goal
    def structural_draft = @structural_draft ||= goal.revision(status: "finalizado")
    def structural_back = goal_path(goal)
end
