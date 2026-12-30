# Planejamento (spec/04 §4, K-01, E-08; the owner's pick F of `planejamento`, "Quatro colunas, até as tarefas"): goals,
# the chosen goal's projects, the chosen project's deliverables, and the chosen deliverable's tasks and own files
# (L-05), with the open work in no project below. `/planejamento?objetivo=GOAL-2` chooses a goal; a project's or a
# deliverable's code in the path (`/planejamento/PROJ-1.3`) chooses that branch. The branch materialises every part here,
# so the page asks no query of its own.
#
# Its JSON face is the whole tree, as an agent reads it (`plan.tree`), or the branch of the goal or the project asked for,
# bounded (PlanningTree::Listing). There a goal Brain does not hold is not found, where the page opens the first one.
class PlanningController < ApplicationController
  include PlanningPage

  command "plan.tree", on: :show, kind: :read, phone: true, ui: true, params: { objetivo: { type: :string, code: true, max: 40 } }, example: { objetivo: "GOAL-91" }

  def show
    respond_to do |format|
      format.html { load_planning(chosen_node) }
      format.json { @listing = PlanningTree::Listing.new(**chosen_branch) }
    end
  end

  private
    # The project or the deliverable a code in the path names; one Brain does not hold is not found.
    def chosen_node
      if (code = params[:id])
        if Codes.split(code)&.first&.match?(Codes::DELIVERABLE_SEQUENCE)
          { deliverable: Deliverable.find_by_code!(code).code }
        else
          { project: Project.find_by_code!(code).code }
        end
      else
        {}
      end
    end

    def chosen_branch
      node = chosen_node

      if (code = node[:project] || Codes.split(node[:deliverable])&.first)
        { project: Project.find_by_code!(code) }
      elsif params[:objetivo].present?
        { goal: Goal.find_by_code!(params[:objetivo]) }
      else
        {}
      end
    end
end
