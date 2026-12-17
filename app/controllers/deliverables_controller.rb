# The form that adds a deliverable to a project (P3-03; E-forms-map `deliverable.new`, gate none): its title, when it is
# due (a date as people type it, read by the server) and its weight in the project's progress. The deliverable's edit,
# state and the structural forms are P3-09's. It opens over Planejamento's page, on the project's branch.
class DeliverablesController < ApplicationController
  include Formable, PlanningPage

  command "plan.add_deliverable", on: :create, kind: :fact, scope: :deliverable, ui: true, irreversible: true,
    params: {
      title: { type: :string, required: true, max: 300 },
      due: { type: :string, input: :due, max: 100 },
      weight: { type: :integer, input: :number, default: 1 }
    }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Contrato do fornecedor assinado", due: "20/12", weight: 2, source: "conversa de 14/12" }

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

  private
    # Read when it is first asked for: a refusal of the params comes before the callbacks, and still puts the form back.
    def project
      @project ||= Project.find_by_code!(params[:project_id])
    end

    def planning_node_path = Nav.record_path(project.code)

    def render_page(status)
      load_planning(project: project.code)
      render "planning/show", status:
    end

    def refused_form(error)
      form_for(:create, url: project_deliverables_path(project.code), back: planning_node_path, values: submitted(:create)).refused(error)
    end
end
