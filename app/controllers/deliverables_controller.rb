# A deliverable's forms (E-forms-map `deliverable.new` and `deliverable.edit`, gate none): Novo entregável (n, P3-03)
# adds one to a project, with its title, when it is due (a date as people type it, read by the server) and its weight in
# the project's progress; Editar (e, P3-09) changes those. Neither is structural (Brain 2's `plan add-deliverable` and
# `plan edit` of a deliverable): anyone present, an agent stating its provenance. Each opens over Planejamento's page, on
# the deliverable's branch. Its state is Deliverables::StatesController's.
class DeliverablesController < ApplicationController
  include Formable, PlanningPage

  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    due: { type: :string, code: true, input: :due, max: 100 },
    weight: { type: :integer, input: :number, default: 1 }
  }.freeze

  # Facts anyone present may state, but never an unattended run (Deliverable's `owner_acts`): the contract says so.
  command "plan.add_deliverable", on: :create, kind: :fact, owner_word: :guarded, scope: :deliverable, ui: true, inverse: "plan.set_deliverable", attended: true,
    params: FIELDS.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Contrato do fornecedor assinado", due: "20/12", weight: 2, source: "conversa de 14/12" }
  command "plan.revise_deliverable", on: :update, kind: :fact, owner_word: :guarded, scope: :deliverable, ui: true, inverse: "events.undo", attended: true,
    params: FIELDS.transform_values { it.except(:required, :default) }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { due: "22/12", weight: 3, source: "conversa de 15/12" }

  def new
    show_form form_for(:create, url: project_deliverables_path(project.code), back: planning_node_path)
  end

  def create
    given = submitted(:create)
    deliverable = project.add_deliverable(title: given[:title], due: given[:due].presence, weight: given[:weight].presence || 1, **provenance)

    respond_to do |format|
      format.html { redirect_to Nav.record_path(deliverable.code), status: :see_other, notice: t("forms.plan.add_deliverable.done", code: deliverable.code) }
      format.json { @deliverable = deliverable; render :create, layout: "command", status: :created }
    end
  end

  # Editar (e), the dialog over the deliverable's branch with its fields as they are.
  def edit
    show_form edit_form
  end

  def update
    before = deliverable.snapshot
    deliverable.revise(**submitted(:update).symbolize_keys.slice(*Deliverable::EDITABLE), **provenance)
    summary = t(before == deliverable.snapshot ? "planning.writes.unchanged" : "planning.writes.revised", code: deliverable.code)

    respond_to do |format|
      format.html { redirect_to Nav.record_path(deliverable.code), status: :see_other, notice: summary }
      format.json { render "deliverables/show", layout: "command", locals: { deliverable:, summary: } }
    end
  end

  private
    # Read when it is first asked for: a refusal of the params comes before the callbacks, and still puts the form back.
    def project
      @project ||= Project.find_by_code!(params[:project_id])
    end

    def deliverable
      @deliverable ||= Deliverable.find_by_code!(params[:id])
    end

    def planning_node_path = Nav.record_path(project.code)

    def render_page(status)
      load_planning(action_name.in?(%w[ edit update ]) ? { deliverable: deliverable.code } : { project: project.code })
      render "planning/show", status:
    end

    def edit_form(values: {})
      original = { "title" => deliverable.title, "due" => deliverable.due_on&.iso8601, "weight" => deliverable.weight.to_s }

      form_for(:update, url: deliverable_path(deliverable), method: :patch, values: original.merge(values.stringify_keys), originals: original,
        changed_only: true, back: Nav.record_path(deliverable.code), title_values: { code: deliverable.code })
    end

    def refused_form(error)
      if action_name == "update"
        edit_form(values: submitted(:update)).refused(error)
      else
        form_for(:create, url: project_deliverables_path(project.code), back: planning_node_path, values: submitted(:create)).refused(error)
      end
    end
end
