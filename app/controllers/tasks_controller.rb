# Tarefas and a task's page (spec/04 §4, E-20, G-10; the owner's picks A of `tarefas` and A of `tarefa`, the latter with
# the timeline of D), and the forms that open and edit a task (P3-03; E-15, the pick A of `nova-tarefa`, "Diálogo com
# todos os campos"). Task::Board and Task::Page compute every part, so the pages ask no query of their own and the same
# number for any number of tasks. The other writes (close, drop, reopen, park, drag) are P3-07's.
class TasksController < ApplicationController
  include Formable

  VIEWS = %w[ quadro lista ].freeze

  # A task's form fields, as the command declares them: the one place they are listed, for the dialog and for an agent.
  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    list: { type: :string, enum: Task::Listable::LISTS, input: :select, default: "mine" },
    owner: { type: :string, input: :combobox, source: :people },
    due: { type: :string, input: :due, max: 100 },
    effort: { type: :string, input: :effort, max: 100 },
    project: { type: :string, input: :combobox, source: :projects },
    priority: { type: :string, enum: %w[ normal alta baixa ], input: :select, default: "normal" },
    deliverable: { type: :string, input: :combobox, source: :deliverables },
    people: { type: :strings, input: :combobox, source: :people },
    link: { type: :string, max: 2_000, input: :text }
  }.freeze

  command "actions.open", on: :create, kind: :fact, scope: :task, ui: true, irreversible: true,
    params: FIELDS.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Ligar para a farinheira", list: "mine", due: "sex", effort: "30m", project: "PROJ-91", priority: "alta",
      source: "conversa de 14/12" }
  command "actions.update", on: :update, kind: :fact, scope: :task, ui: true, irreversible: true,
    params: FIELDS.except(:people).transform_values { it.except(:required, :default) }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { due: "20/12", effort: "1h30" }

  # The board or the list (`?vista=lista`), filtered by one card of the KPI strip (`?filtro=atrasadas`).
  def index
    load_board
  end

  def show
    load_page
  end

  # Nova tarefa (n), the dialog over the board.
  def new
    show_form form_for(:create, url: tasks_path, back: tasks_path)
  end

  def create
    task = Task.open(**open_arguments, **provenance)

    respond_to do |format|
      format.html { redirect_to task_path(task), status: :see_other, notice: t("forms.actions.open.done", code: task.code) }
      format.json { @task = task; render :create, layout: "command", status: :created }
    end
  end

  # Editar (e), the dialog over the task with its fields as they are, or Prazo (t) alone (`/tarefas/:id/prazo`, whose route
  # says `so: due`).
  def edit
    task = Task.find_by_code!(params[:id])

    show_form edit_form(task, only: only_field)
  end

  def update
    task = Task.find_by_code!(params[:id])
    before = task.state.merge(task.due_state)
    @task = task.tap { it.revise(update_changes, **provenance) }

    respond_to do |format|
      format.html do
        redirect_to task_path(@task), status: :see_other,
          notice: t(before == @task.state.merge(@task.due_state) ? "forms.actions.update.unchanged" : "forms.actions.update.done", code: @task.code)
      end
      format.json { render :update, layout: "command" }
    end
  end

  private
    def load_board
      @board = Task::Board.new(filter: params[:filtro])
      @view = params[:vista].presence_in(VIEWS) || VIEWS.first

      @columns = @board.columns
      @kpis = @board.kpis
      @waiting = @board.waiting
      @watching = @board.watching
      @any = @kpis.values.any?(&:positive?) || @watching.any?
    end

    def load_page
      @page = Task::Page.new(params[:id])
      @task = @page.task
    end

    # The page behind a dialog: the board for a new task, the task's page for an edit.
    def render_page(status)
      if action_name.in?(%w[ edit update ])
        load_page
        render :show, status:
      else
        load_board
        render :index, status:
      end
    end

    # The one field a narrowed edit shows, as its route says (Prazo's).
    def only_field
      request.path_parameters[:so].presence_in(%w[ due ])
    end

    def edit_form(task, only: nil, values: {})
      original = edit_values(task)

      form_for(:update, url: only == "due" ? due_task_path(task) : task_path(task), method: :patch, values: original.merge(values.stringify_keys), originals: original, changed_only: true, only:,
        back: task_path(task), title_values: { code: task.code })
    end

    # The task as its form shows it: what an edit would leave be, and the owner blank when it is the owner's own.
    def edit_values(task)
      { "title" => task.title, "list" => task.list, "owner" => (task.owner.slug unless task.owner.owner?), "due" => task.due_on&.iso8601,
        "effort" => (Effort.format(task.effort_minutes) if task.effort_minutes), "project" => task.project&.code, "priority" => task.priority,
        "deliverable" => task.deliverable&.code, "link" => task.link }
    end

    # What an owner or an agent says to open a task: the declared params, text as the domain reads it.
    def open_arguments
      given = submitted(:create)

      { title: given[:title], list: given[:list].presence, owner: given[:owner].presence, due_on: given[:due].presence, effort: given[:effort].presence,
        project: given[:project].presence, deliverable: given[:deliverable].presence, priority: given[:priority].presence || "normal",
        people: given[:people] || [], link: given[:link].presence }.compact_blank.merge(title: given[:title].to_s)
    end

    # An edit says only what changed: a key it does not send stays, and one it sends blank clears (U11).
    def update_changes
      changes = submitted(:update).symbolize_keys.except(:prov, :source)
      changes[:owner] = "eu" if changes[:owner] == ""
      changes[:link] = nil if changes[:link] == ""
      changes
    end

    # What the owner typed, put back in the dialog with the refusal beside the field it names.
    def refused_form(error)
      form = if action_name.in?(%w[ edit update ])
        edit_form(Task.find_by_code!(params[:id]), only: only_field, values: submitted(:update))
      else
        form_for(:create, url: tasks_path, back: tasks_path, values: submitted(:create))
      end

      form.refused(error)
    end
end
