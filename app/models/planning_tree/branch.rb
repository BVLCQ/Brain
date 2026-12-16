# Planejamento as the owner's pick F of `planejamento` reads it ("Quatro colunas, até as tarefas"): the planning tree one
# branch at a time, as chained columns. Every goal; the chosen goal's projects, each with its open tasks; the chosen
# project's deliverables, each with how its tasks stand, and the project's tasks that sit on no deliverable; and the
# chosen deliverable with its tasks and only its own files (L-05). Choosing a deliverable chooses its project and goal;
# choosing a project, its goal. With nothing chosen, the first goal and its first project open, on the first deliverable
# with open work. Everything is materialised here: the page asks no query of its own, and the same number for any number
# of tasks or deliverables.
class PlanningTree::Branch
  # A task as the branch lists it, with where it stands for the owner (`state`): depois, aberta, fazendo, bloqueada or
  # fechada on his own list, or the list it waits or is watched in.
  TaskRow = Data.define(:id, :title, :list, :state, :owner, :due, :due_suggested, :overdue_days, :deliverable) do
    def open?
      state != "fechada"
    end
  end
  # How a set of tasks stands: done of all, and how many are open, late or blocked.
  TaskCount = Data.define(:total, :done, :open, :late, :blocked)

  attr_reader :tree

  # Codes in any accepted form (C-04); one that names nothing in the tree is ignored.
  def initialize(goal: nil, project: nil, deliverable: nil, tree: PlanningTree.new)
    @tree = tree
    @wanted = { goal: Codes.parse(goal), project: Codes.parse(project), deliverable: Codes.parse(deliverable) }
  end

  def goals
    tree.goals
  end

  def goal
    @goal ||= goals.find { |goal| goal.projects.any? { it.id == wanted_project } } || goals.find { it.id == @wanted[:goal] } || goals.first
  end

  def project
    @project ||= goal&.then { |goal| goal.projects.find { it.id == wanted_project } || goal.projects.first }
  end

  def deliverable
    @deliverable ||= project&.then { |project| project.deliverables.find { it.id == @wanted[:deliverable] } || first_with_work(project) }
  end

  # The chosen deliverable's tasks: the open first, by due date (the undated last), then by code.
  def deliverable_tasks
    deliverable ? in_order(tasks.select { it.deliverable == deliverable.id }) : []
  end

  # The chosen project's tasks that sit on none of its deliverables.
  def loose_tasks
    project ? in_order(tasks_of(project.id).reject(&:deliverable)) : []
  end

  # The chosen deliverable's own documents, one row per document (L-05).
  def files
    @files ||= deliverable ? LinkedFiles.new(deliverable.id).files : []
  end

  def deliverable_count(code)
    count(tasks.select { it.deliverable == code })
  end

  def project_count(code)
    count(tasks_of(code))
  end

  # The whole tree's totals, for the page's line: goals, projects, deliverables and the late ones.
  def totals
    projects = goals.flat_map(&:projects)
    deliverables = projects.flat_map(&:deliverables)

    { goals: goals.size, projects: projects.size, deliverables: deliverables.size, late: deliverables.count { it.overdue_days.positive? } }
  end

  def to_h
    { goal: goal&.id, project: project&.id, deliverable: deliverable&.id, deliverable_tasks:, loose_tasks:, files:, totals:,
      counts: (project&.deliverables || []).to_h { [ it.id, deliverable_count(it.id) ] } }
  end

  private
    def wanted_project
      @wanted[:project] || (Codes.split(@wanted[:deliverable])&.first if @wanted[:deliverable])
    end

    # F's default: the first deliverable not cancelled with open work, else the first not cancelled, else the first.
    def first_with_work(project)
      standing = project.deliverables.reject { it.status == "cancelado" }
      standing.find { |deliverable| tasks.any? { it.deliverable == deliverable.id && it.open? } } || standing.first || project.deliverables.first
    end

    def tasks_of(project_code)
      tasks.select { @project_of[it.id] == project_code }
    end

    def count(tasks)
      TaskCount.new(total: tasks.size, done: tasks.count { !it.open? }, open: tasks.count(&:open?),
        late: tasks.count { it.overdue_days.positive? }, blocked: tasks.count { it.state == "bloqueada" })
    end

    def in_order(tasks)
      tasks.sort_by { [ it.open? ? 0 : 1, it.due&.iso8601 || "9999", it.id ] }
    end

    # Every task of the chosen goal's projects but the dropped ones, once, with whether an open blocker holds it.
    def tasks
      @tasks ||= begin
        records = goal ? Task.joins(:project).where(projects: { code: goal.projects.map(&:id) }).where.not(status: "descartada")
          .includes(:owner, :project, :deliverable).order(:code).to_a : []
        blocked = TaskBlock.where(blocked_id: records.map(&:id), blocker_id: Task.active.select(:id)).distinct.pluck(:blocked_id).to_set
        @project_of = records.to_h { [ it.code, it.project.code ] }

        records.map { row_of(it, blocked: it.open? && blocked.include?(it.id)) }
      end
    end

    def row_of(task, blocked:)
      TaskRow.new(id: task.code, title: task.title, list: task.list, state: state_of(task, blocked), owner: task.owner.name, due: task.due_on,
        due_suggested: task.due_suggested, overdue_days: task.days_late, deliverable: task.deliverable&.code)
    end

    def state_of(task, blocked)
      if !task.open?
        "fechada"
      elsif task.list != "mine"
        task.list
      elsif task.parked?
        "depois"
      elsif blocked || task.status == "aguardando"
        "bloqueada"
      else
        task.status
      end
    end
end
