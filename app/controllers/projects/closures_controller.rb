# Fechar (f) on a project's branch in Planejamento (P3-09, D-04): the project's status becomes `finalizado`, behind the
# structural gate, which shows the diff and asks a reason (StructuralChange). Its undo is the revision back to the status
# it had.
class Projects::ClosuresController < ApplicationController
  include StructuralChange

  command "plan.close_project", on: :create, kind: :owner_act, gate: :structural, scope: :project, ui: true, inverse: "events.undo",
    params: GoalsController::STRUCTURAL, example: { reason: "o cardápio de Natal saiu" }

  structural :create, event: "project_revised"

  def create
    project.revise(status: "finalizado", reason: params.dig(:project, :reason), evidence: params.dig(:project, :evidence))

    respond_to do |format|
      format.html { redirect_to Nav.record_path(project.code), status: :see_other, notice: t("planning.writes.closed", code: project.code) }
      format.json { render "planning/node", layout: "command", locals: { node: project, summary: t("planning.writes.closed", code: project.code) } }
    end
  end

  private
    def project
      @project ||= Project.find_by_code!(params[:project_id])
    end

    def structural_node = project
    def structural_draft = @structural_draft ||= project.revision(status: "finalizado")
    def structural_back = Nav.record_path(project.code)
end
