# Planejamento (K-01, E-08; Brain 2's model goals and projects): goals → projects → deliverables in code order, each
# with its computed progress beside what the owner declared, its health, the late deliverables and the next one due,
# and each deliverable with the count of its own files (L-05). Then the owner's open tasks in no project, "Fora do
# plano". A goal's health is its worst project's, taken from the projects' health computed once.
class PlanningTree
  GoalNode = Data.define(:id, :title, :status, :horizon, :progress, :declared, :health, :projects)
  ProjectNode = Data.define(:id, :title, :status, :owner, :progress, :declared, :health, :late, :next_due, :last_activity, :deliverables)
  # Brain 2's deliverable keys, and the number of documents linked to it.
  DeliverableNode = Data.define(:id, :title, :status, :due, :done_date, :weight, :overdue_days, :due_in, :file_count)
  NextDue = Data.define(:id, :title, :date)
  OutsideTask = Data.define(:id, :title, :status, :due, :parked)

  class << self
    def deliverable_node(deliverable, file_count:)
      DeliverableNode.new(id: deliverable.code, title: deliverable.title, status: deliverable.state, due: deliverable.due_on,
        done_date: deliverable.done_on, weight: deliverable.weight, overdue_days: deliverable.days_late, due_in: deliverable.due_in, file_count:)
    end

    # The latest declaration, from those already loaded: shown beside the computed progress, never in its place.
    def declared(node)
      if (declaration = node.progress_declarations.max_by { [ it.declared_on, it.id ] })
        { pct: declaration.pct, date: declaration.declared_on, note: declaration.note }
      end
    end

    def next_due(project)
      if (deliverable = project.next_due)
        NextDue.new(id: deliverable.code, title: deliverable.title, date: deliverable.due_on)
      end
    end

    def file_counts(deliverables)
      Artifact.where(deliverable_code: deliverables.map(&:code)).group(:deliverable_code).count
    end

    # The names of the projects' owners, by the slug a ProjectNode keeps, for the pages that show them.
    def owner_names(projects)
      Person.where(slug: projects.filter_map(&:owner)).pluck(:slug, :name).to_h
    end
  end

  attr_reader :goal

  # One goal's branch, or the whole tree.
  def initialize(goal: nil)
    @goal = goal
  end

  def goals
    @goals ||= begin
      goals = (goal ? Goal.where(id: goal) : Goal.all).includes(:progress_declarations, projects: [ :owner, :deliverables, :progress_declarations ]).sort_by(&:code_number)
      files = self.class.file_counts(goals.flat_map(&:plan_deliverables))
      movement = Project::Movement.new(goals.flat_map(&:projects))

      goals.map do |goal|
        projects = goal.projects_in_order.map { project_node(it, files, movement) }
        GoalNode.new(id: goal.code, title: goal.title, status: goal.status, horizon: goal.horizon_on, progress: goal.progress,
          declared: self.class.declared(goal), health: Health.worst(projects.map { [ it.id, it.health ] }) || Health.new(level: "em-dia", reason: ""),
          projects:)
      end
    end
  end

  # The owner's open tasks in no project (E-08).
  def outside_plan
    Task.outside_plan.order(:code).map { OutsideTask.new(id: it.code, title: it.title, status: it.status, due: it.due_on, parked: it.parked?) }
  end

  def to_h
    { goals:, outside_plan: }
  end

  private
    def project_node(project, files, movement)
      last = movement.last_activity_on(project)

      ProjectNode.new(id: project.code, title: project.title, status: project.status, owner: project.owner&.slug, progress: project.progress,
        declared: self.class.declared(project), health: project.health(last, movement:), late: project.late_deliverables.map(&:code),
        next_due: self.class.next_due(project), last_activity: last,
        deliverables: project.plan_deliverables.map { self.class.deliverable_node(it, file_count: files.fetch(it.code, 0)) })
    end
end
