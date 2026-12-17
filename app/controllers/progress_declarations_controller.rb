# Declarar progresso (g) of a goal or a project (P3-09, K-01; Brain 2's `progress <node> <pct>`): the owner's own reading
# of how far it is, a whole percentage with a note, shown beside the progress the model computes and never in its place.
# It is the owner's (ADR-0003 class 3: in his session, or relayed with his words), records no PlanChange (it shapes no
# tree), and the latest one stands; retracting it brings the one before back into view. Each undoes the other.
class ProgressDeclarationsController < ApplicationController
  include Formable, GoalPage, PlanningPage

  command "plan.declare_progress", on: :create, kind: :owner_act, scope: :progress, ui: true, inverse: "plan.retract_progress",
    params: { pct: { type: :integer, required: true, input: :number }, note: { type: :string, max: 1_000, input: :textarea } },
    example: { pct: 40, note: "a obra da cozinha andou mais rápido que o previsto" }
  command "plan.retract_progress", on: :destroy, kind: :owner_act, ui: true, inverse: "plan.declare_progress", example: {}

  def new
    show_form progress_form
  end

  def create
    given = submitted(:create)
    declaration = node.declare_progress(given[:pct], note: given[:note])
    summary = t("planning.writes.progress_declared", code: node.code, pct: declaration.pct)

    respond_to do |format|
      format.html { redirect_to node_path, status: :see_other, notice: summary }
      format.json { render "planning/node", layout: "command", status: :created, locals: { node:, summary: } }
    end
  end

  def destroy
    begin
      node.retract_progress
    rescue Brain::Error::Validation => error
      # Nothing declared to retract: the owner's page says so in a toast; the JSON face, in F-06's shape.
      raise unless form_post?
      return redirect_to node_path, status: :see_other, alert: Form::Definition.owner_words(error.message)
    end
    summary = t("planning.writes.progress_retracted", code: node.code)

    respond_to do |format|
      format.html { redirect_to node_path, status: :see_other, notice: summary }
      format.json { render "planning/node", layout: "command", locals: { node: node.reload, summary: } }
    end
  end

  private
    # The goal or the project the path names, in any accepted form.
    def node
      @node ||= case Codes.split(Codes.parse(params[:node_id]))&.first
      when "GOAL" then Goal.find_by_code!(params[:node_id])
      else Project.find_by_code!(params[:node_id])
      end
    end

    def node_path
      node.is_a?(Goal) ? goal_path(node) : Nav.record_path(node.code)
    end

    # The page behind the dialog: the goal's page, or the project's branch in Planejamento.
    def render_page(status)
      if node.is_a?(Goal)
        load_goal_page(node.code, tab: "visao")
        render "goals/show", status:
      else
        load_planning(project: node.code)
        render "planning/show", status:
      end
    end

    def progress_form(values: {})
      declared = node.declared_progress

      form_for(:create, url: progress_declaration_path(node.code), back: node_path, values:,
        title_values: { code: node.code, computed: helpers.planning_pct(node.progress.pct) },
        aside: ({ partial: "progress_declarations/declared", locals: { node:, declared: } } if declared))
    end

    def refused_form(error)
      progress_form(values: submitted(:create)).refused(error)
    end
end
