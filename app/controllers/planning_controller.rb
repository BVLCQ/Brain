# Planejamento (spec/04 §4, K-01, E-08; the owner's pick F of `planejamento`, "Quatro colunas, até as tarefas"): goals,
# the chosen goal's projects, the chosen project's deliverables, and the chosen deliverable's tasks and own files
# (L-05), with the open work in no project below. `/planejamento?objetivo=GOAL-2` chooses a goal; a project's or a
# deliverable's code in the path (`/planejamento/PROJ-1.3`) chooses that branch. Read-only until P3-09 adds the writes:
# the branch materialises every part here, so the page asks no query of its own.
class PlanningController < ApplicationController
  def show
    branch = PlanningTree::Branch.new(goal: params[:objetivo], **chosen_node)

    @goals = branch.goals
    @goal, @project, @deliverable = branch.goal, branch.project, branch.deliverable
    @totals = branch.totals
    @project_counts = @goal ? @goal.projects.to_h { [ it.id, branch.project_count(it.id) ] } : {}
    @owners = PlanningTree.owner_names(@goal ? @goal.projects : [])
    @deliverable_counts = @project ? @project.deliverables.to_h { [ it.id, branch.deliverable_count(it.id) ] } : {}
    @loose_tasks = branch.loose_tasks
    @tasks = branch.deliverable_tasks
    @files = branch.files
    @outside_plan = branch.tree.outside_plan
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
end
