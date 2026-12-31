# Tarefas and a task's page (spec/04 §4, E-20, G-10; the owner's picks A of `tarefas` and A of `tarefa`, the latter with
# the timeline of D), and the forms that open and edit a task (P3-03; E-15, the pick A of `nova-tarefa`, "Diálogo com
# todos os campos"). Task::Board and Task::Page compute every part, so the pages ask no query of their own and the same
# number for any number of tasks. Its other writes (close, reopen, drop, park, confirm a due date, the board's move) each
# have a controller of their own under Tasks:: (P3-07).
class TasksController < ApplicationController
  include Formable

  phone_pages :index, :show, :new, :edit

  VIEWS = %w[ quadro lista ].freeze

  # A task's form fields, as the command declares them: the one place they are listed, for the dialog and for an agent.
  FIELDS = {
    title: { type: :string, required: true, max: 300 },
    list: { type: :string, enum: Task::Listable::LISTS, input: :select, default: "mine" },
    owner: { type: :string, input: :combobox, source: :people },
    due: { type: :string, code: true, input: :due, max: 100 },
    effort: { type: :string, input: :effort, max: 100 },
    project: { type: :string, code: true, input: :combobox, source: :projects },
    priority: { type: :string, enum: %w[ normal alta baixa ], input: :select, default: "normal" },
    deliverable: { type: :string, code: true, input: :combobox, source: :deliverables },
    people: { type: :strings, input: :combobox, source: :people },
    blocked: { type: :strings, input: :combobox, source: :tasks, max_items: 50 },
    link: { type: :string, max: 2_000, input: :text }
  }.freeze

  # Why an agent suggests the date it gives (G-09): the owner's own date is firm and has none, so no form shows it.
  DUE_REASON = { due_reason: { type: :string, max: 1_000, input: :none } }.freeze

  # The candidates of a refusal (`duplicate_suspected`) that the caller judged to be other tasks (G-08), by their codes.
  JUDGED = { not_duplicate_of: { type: :strings, code: true, max_items: 50, input: :none } }.freeze

  command "actions.open", on: :create, kind: :fact, phone: FIELDS.keys, owner_word: :guarded, scope: :task, ui: true, inverse: "events.undo",
    params: FIELDS.merge(DUE_REASON, JUDGED, Brain::Commands::Declaration::PROVENANCE),
    example: { title: "Ligar para a farinheira", list: "mine", due: "sex", effort: "30m", project: "PROJ-91", priority: "alta",
      source: "conversa de 14/12" }
  command "actions.update", on: :update, kind: :fact, phone: %i[ title list due ], owner_word: :guarded, scope: :task, ui: true, inverse: "events.undo",
    params: FIELDS.transform_values { it.except(:required, :default) }.merge(DUE_REASON, Brain::Commands::Declaration::PROVENANCE),
    example: { due: "20/12", effort: "1h30" }

  # The board or the list (`?vista=lista`), filtered by the chosen cards of the KPI strip, which add up (`?filtro=vencem,fazendo`).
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
    task = Task.open_or_propose(**open_arguments, **provenance)
    return render_proposed_again(task) if task.is_a?(Proposal)

    respond_to do |format|
      format.html { redirect_to task_path(task), status: :see_other, notice: with_list_warning(t("forms.actions.open.done", code: task.code), task) }
      format.json do
        @task, @warnings = task, task.list_warnings + task.dropped_alike
        render :create, layout: "command", status: :created
      end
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
    before = revised_state(task)
    @task = task.tap { it.revise(update_changes, **provenance) }

    respond_to do |format|
      format.html do
        redirect_to task_path(@task), status: :see_other, notice: with_list_warning(
          t(before == revised_state(@task) ? "forms.actions.update.unchanged" : "forms.actions.update.done", code: @task.code), @task)
      end
      format.json do
        @warnings = @task.list_warnings + due_warnings
        render :update, layout: "command"
      end
    end
  end

  private
    # What an agent alone is told when the owner had dropped it (Task::OpenableAgain): only the JSON face, as his own opens.
    def render_proposed_again(proposal)
      dropped = proposal.target
      render json: { ok: true, data: { proposal: proposal.code, dropped: dropped.code, status: proposal.status },
        summary: t("tasks.again.proposed", proposal: proposal.code, dropped: dropped.code, title: dropped.title) }
    end

    def load_board
      @board = Task::Board.new(filters: params[:filtro])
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
        "deliverable" => task.deliverable&.code, "people" => task.people.order(:slug).map(&:slug), "blocked" => task.blocked_by.order(:code).map(&:code),
        "link" => task.link }
    end

    # What an owner or an agent says to open a task: the declared params, text as the domain reads it.
    def open_arguments
      given = submitted(:create)

      { title: given[:title], list: given[:list].presence, owner: given[:owner].presence, due_on: given[:due].presence, due_reason: given[:due_reason].presence,
        effort: given[:effort].presence, project: given[:project].presence, deliverable: given[:deliverable].presence, priority: given[:priority].presence || "normal",
        people: given[:people] || [], blocked_by: given[:blocked] || [], link: given[:link].presence, not_duplicate_of: given[:not_duplicate_of] || [] }.compact_blank.merge(title: given[:title].to_s)
    end

    # An edit says only what changed: a key it does not send stays, and one it sends blank clears (U11).
    def update_changes
      changes = submitted(:update).symbolize_keys.except(:prov, :source)
      changes[:owner] = "eu" if changes[:owner] == ""
      changes[:link] = nil if changes[:link] == ""
      changes
    end

    # What an agent reads when its date did not take the place of the owner's: which one waits for him, and where.
    def due_warnings
      return [] if Current.owner_voice? || submitted(:update)[:due].blank?

      @task.due_proposals.map { t("tasks.warnings.due_waits", task: @task.code, day: it.due_on.strftime("%d/%m/%Y"), code: it.code) }
    end

    # What an edit compares to say whether it changed anything: the fields, the due date, the people and the blockers.
    def revised_state(task)
      task.reload.state.merge(task.due_state, people: task.people.map(&:slug).sort, blocked: task.blocked_by.map(&:code).sort)
    end

    # L-21: the owner's own task on a list for what others owe or what he watches is accepted, and the toast says so, in
    # the list's name as the page shows it (never the list's internal name, pitfall 9).
    def with_list_warning(notice, task)
      task.list_warnings.any? ? "#{notice} #{t("tasks.warnings.list_owned_by_owner_page", list: t(task.list, scope: "tasks.lists"))}" : notice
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
