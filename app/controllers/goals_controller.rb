# A goal's page (spec/04 §4, K-01; the owner's pick B of `goal`, "Abas: Visão · Projetos · Decisões · Exportar"): the
# view opens short (the numbers, why, health and the plan's history), and the projects with their deliverables and own
# files (L-05), the decisions and wins, and the export each sit in a tab of their own (`?aba=`); the tabs extensions that
# are on register on a goal follow (spec/11 §3, P2-12; a Core tab's name is never taken). Goal::Page materialises every
# part here, so the page asks no query of its own. Exporting is `doors.export`'s, and its folder Goals::ExportFoldersController's.
#
# The writes (P3-09, D-04): Novo objetivo (o, over Planejamento), Editar (e, over the goal's page) and Remover (x, only
# while nothing refers to it) go behind the structural gate, which shows the diff and asks a reason (StructuralChange).
class GoalsController < ApplicationController
  include Formable, GoalPage, PlanningPage

  phone_pages :show

  # After Formable, so its refusals of a button (Remover) answer before Formable's of a form.
  include StructuralChange

  TABS = %w[ visao projetos registros exportar ].freeze

  # What the owner and an agent give a goal. The folder its export goes to is his in person (Goals::ExportFoldersController).
  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    horizon: { type: :string, code: true, input: :due, max: 100 },
    why: { type: :string, max: 2_000, input: :textarea }
  }.freeze
  # What the structural gate asks (the reason, in its dialog), and what an agent may cite for it.
  STRUCTURAL = {
    reason: { type: :string, max: 1_000, input: :none },
    evidence: { type: :string, max: 500, input: :none }
  }.freeze

  command "plan.add_goal", on: :create, kind: :owner_act, gate: :structural, scope: :goal, ui: true, inverse: "plan.remove_goal",
    params: FIELDS.merge(STRUCTURAL),
    example: { title: "Encomendas para festas", horizon: "30/06/2027", why: "as festas pagam o forno novo", reason: "conversa com a sócia" }
  command "plan.revise_goal", on: :update, kind: :owner_act, gate: :structural, scope: :goal, ui: true, inverse: "events.undo",
    params: FIELDS.transform_values { it.except(:required) }
      .merge(status: { type: :string, enum: PlanNode::STATUSES, input: :select }).merge(STRUCTURAL),
    example: { title: "Parceria com três produtores locais", status: "congelado", reason: "o dono pediu uma pausa até março" }
  command "plan.remove_goal", on: :destroy, kind: :owner_act, gate: :structural, scope: :goal, ui: true, inverse: "events.undo",
    params: STRUCTURAL, example: { reason: "criado por engano" }

  structural :create, event: "goal_added"
  structural :update, event: "goal_revised"
  structural :destroy, event: "goal_removed"

  def show
    load_goal_page(params[:id])
  end

  # Novo objetivo (o), the dialog over Planejamento.
  def new
    show_form form_for(:create, url: goals_path, back: planning_path)
  end

  def create
    given = submitted(:create)
    @goal = Goal.add(title: given[:title], horizon: given[:horizon].presence, why: given[:why], reason: given[:reason], evidence: given[:evidence])

    respond_to do |format|
      format.html { redirect_to goal_path(@goal), status: :see_other, notice: t("planning.writes.goal_added", code: @goal.code) }
      format.json { render "planning/node", layout: "command", status: :created, locals: { node: @goal, summary: t("planning.writes.goal_added", code: @goal.code) } }
    end
  end

  # Editar (e), the dialog over the goal's page with its fields as they are.
  def edit
    show_form edit_form(goal)
  end

  def update
    given = submitted(:update)
    goal.revise(reason: given[:reason], evidence: given[:evidence], **revision_changes(given))

    respond_to do |format|
      format.html { redirect_to goal_path(goal), status: :see_other, notice: t("planning.writes.revised", code: goal.code) }
      format.json { render "planning/node", layout: "command", locals: { node: goal, summary: t("planning.writes.revised", code: goal.code) } }
    end
  end

  # Remover (x): only while nothing refers to it, which the gate's preview has already said.
  def destroy
    given = submitted(:destroy)
    goal.remove(reason: given[:reason], evidence: given[:evidence])

    respond_to do |format|
      format.html { redirect_to planning_path, status: :see_other, notice: t("planning.writes.removed", code: goal.code) }
      format.json { render "planning/removed", layout: "command", locals: { node: goal } }
    end
  end

  private
    def goal
      @goal ||= Goal.find_by_code!(params[:id])
    end

    # The page behind a dialog: Planejamento for a new goal, the goal's page for an edit.
    def render_page(status)
      if action_name.in?(%w[ new create ])
        load_planning({})
        render "planning/show", status:
      else
        load_goal_page(goal.code)
        render :show, status:
      end
    end

    def edit_form(goal, values: {})
      original = { "title" => goal.title, "status" => goal.status, "horizon" => goal.horizon_on&.iso8601, "why" => goal.why }

      form_for(:update, url: goal_path(goal), method: :patch, values: original.merge(values.stringify_keys), originals: original, changed_only: true,
        back: goal_path(goal), title_values: { code: goal.code })
    end

    def refused_form(error)
      if action_name == "update"
        edit_form(goal, values: submitted(:update)).refused(error)
      else
        form_for(:create, url: goals_path, back: planning_path, values: submitted(:create)).refused(error)
      end
    end

    # An edit says only what changed: a key it does not send stays, and one it sends blank clears (U11).
    def revision_changes(given)
      given.symbolize_keys.slice(*Goal::EDITABLE)
    end

    def structural_node
      goal if action_name.in?(%w[ update destroy ])
    end

    def structural_draft
      @structural_draft ||= case action_name
      when "create"
        given = submitted(:create)
        Goal.addition(title: given[:title], horizon: given[:horizon].presence, why: given[:why])
      when "update" then goal.revision(**revision_changes(submitted(:update)))
      when "destroy" then goal.removal
      end
    end

    def structural_back
      action_name == "create" ? planning_path : goal_path(goal)
    end
end
