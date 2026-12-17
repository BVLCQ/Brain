# A project's writes (P3-09, D-04): Novo projeto (p, under the chosen goal), Editar projeto (r) and Remover projeto (x,
# only while nothing refers to it), each behind the structural gate, which shows the diff and asks a reason
# (StructuralChange). The forms open over Planejamento, on the project's branch; the project itself has no page of its
# own yet, so its code opens that branch.
class ProjectsController < ApplicationController
  include Formable, PlanningPage
  # After Formable, so its refusals of a button (Remover) answer before Formable's of a form.
  include StructuralChange

  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    owner: { type: :string, input: :combobox, source: :people, max: 200 }
  }.freeze

  command "plan.add_project", on: :create, kind: :owner_act, gate: :structural, scope: :project, ui: true, inverse: "plan.remove_project",
    params: FIELDS.merge(GoalsController::STRUCTURAL),
    example: { title: "Feira de produtores em janeiro", owner: "marina-demo", reason: "a sócia vai cuidar das feiras" }
  command "plan.revise_project", on: :update, kind: :owner_act, gate: :structural, scope: :project, ui: true, inverse: "events.undo",
    params: FIELDS.transform_values { it.except(:required) }
      .merge(status: { type: :string, enum: PlanNode::STATUSES, input: :select }).merge(GoalsController::STRUCTURAL),
    example: { title: "Cardápio de Natal e Ano-Novo", owner: "heitor-demo", reason: "o padeiro-chefe assume as encomendas" }
  command "plan.remove_project", on: :destroy, kind: :owner_act, gate: :structural, scope: :project, ui: true, inverse: "events.undo",
    params: GoalsController::STRUCTURAL, example: { reason: "fica para o ano que vem" }

  structural :create, event: "project_added"
  structural :update, event: "project_revised"
  structural :destroy, event: "project_removed"

  # Novo projeto (p), the dialog over the goal's branch.
  def new
    show_form new_form
  end

  def create
    given = submitted(:create)
    project = goal.add_project(title: given[:title], owner: given[:owner].presence, reason: given[:reason], evidence: given[:evidence])

    respond_to do |format|
      format.html { redirect_to Nav.record_path(project.code), status: :see_other, notice: t("planning.writes.project_added", code: project.code) }
      format.json { render "planning/node", layout: "command", status: :created, locals: { node: project, summary: t("planning.writes.project_added", code: project.code) } }
    end
  end

  # Editar projeto (r), the dialog over the project's branch with its fields as they are.
  def edit
    show_form edit_form(project)
  end

  def update
    given = submitted(:update)
    project.revise(reason: given[:reason], evidence: given[:evidence], **revision_changes(given))

    respond_to do |format|
      format.html { redirect_to Nav.record_path(project.code), status: :see_other, notice: t("planning.writes.revised", code: project.code) }
      format.json { render "planning/node", layout: "command", locals: { node: project, summary: t("planning.writes.revised", code: project.code) } }
    end
  end

  # Remover projeto (x): only while nothing refers to it, which the gate's preview has already said.
  def destroy
    given = submitted(:destroy)
    goal_code = project.goal.code
    project.remove(reason: given[:reason], evidence: given[:evidence])

    respond_to do |format|
      format.html { redirect_to planning_path(objetivo: goal_code), status: :see_other, notice: t("planning.writes.removed", code: project.code) }
      format.json { render "planning/removed", layout: "command", locals: { node: project } }
    end
  end

  private
    def goal
      @goal_record ||= Goal.find_by_code!(params[:goal_id])
    end

    def project
      @project_record ||= Project.find_by_code!(params[:id])
    end

    # The branch behind a dialog: the goal's, for a new project; the project's own, for an edit.
    def render_page(status)
      load_planning(action_name.in?(%w[ new create ]) ? { goal: goal.code } : { project: project.code })
      render "planning/show", status:
    end

    def new_form(values: {})
      form_for(:create, url: goal_projects_path(goal.code), back: planning_path(objetivo: goal.code), values:, title_values: { code: goal.code })
    end

    def edit_form(project, values: {})
      original = { "title" => project.title, "status" => project.status, "owner" => project.owner&.slug }

      form_for(:update, url: plan_project_path(project), method: :patch, values: original.merge(values.stringify_keys), originals: original, changed_only: true,
        back: Nav.record_path(project.code), title_values: { code: project.code })
    end

    def refused_form(error)
      action_name == "update" ? edit_form(project, values: submitted(:update)).refused(error) : new_form(values: submitted(:create)).refused(error)
    end

    def revision_changes(given)
      given.symbolize_keys.slice(*Project::EDITABLE)
    end

    def structural_node
      project if action_name.in?(%w[ update destroy ])
    end

    def structural_draft
      @structural_draft ||= case action_name
      when "create"
        given = submitted(:create)
        goal.project_addition(title: given[:title], owner: given[:owner].presence)
      when "update" then project.revision(**revision_changes(submitted(:update)))
      when "destroy" then project.removal
      end
    end

    def structural_back
      action_name == "create" ? planning_path(objetivo: goal.code) : Nav.record_path(project.code)
    end
end
