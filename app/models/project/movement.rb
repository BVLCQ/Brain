# What the tasks, decisions, documents, wins and marked deliverables of these projects say of how each one goes: the last day anything
# moved, the owner's late tasks, and whether work is open. Each is asked of the database once for all of them, and only when
# somebody wants it, so a tree of many projects (PlanningTree) asks as much as one of one. A project alone is a list of one (Project::Trackable).
class Project::Movement
  # The project of a win: the one it is on, or that of its deliverable or of its task.
  WINS_REF = <<~SQL.squish
    LEFT JOIN deliverables ON wins.ref_type = 'Deliverable' AND deliverables.id = wins.ref_id
    LEFT JOIN tasks ON wins.ref_type = 'Task' AND tasks.id = wins.ref_id
  SQL
  WINS_PROJECT = Arel.sql("CASE wins.ref_type WHEN 'Project' THEN wins.ref_id ELSE COALESCE(deliverables.project_id, tasks.project_id) END")

  def initialize(projects)
    @projects = projects
  end

  # The last day something happened in the project: its tasks (and what was done to them), decisions, documents, wins, and
  # deliverables marked.
  def last_activity_on(project)
    @last_days ||= [ by_project(Task).maximum(:opened_on), task_events, by_project(Decision).maximum(:decided_on), marked_deliverables, wins ]
    [ *@last_days.map { it[project.id] }, documents[project.code] ].compact.max
  end

  # Brain 2 counts the tasks whose owner is the Brain's owner, whatever their list; before the owner's record exists
  # (a fresh install) there are none.
  def owners_late_tasks(project)
    @late ||= Task.where(project: @projects, owner: Person.where(owner: true)).late.order(:code).group_by(&:project_id)
    @late.fetch(project.id, [])
  end

  def open_task?(project)
    @open ||= Task.active.where(project: @projects).distinct.pluck(:project_id).to_set
    @open.include?(project.id)
  end

  private
    def by_project(records) = records.where(project: @projects).group(:project_id)

    def task_events
      # CROSS JOIN is how SQLite is told to go from these projects' tasks to their events, and not over every event there is.
      by_project(Task).joins("CROSS JOIN events ON events.eventable_type = 'Task' AND events.eventable_id = tasks.id").maximum("events.occurred_on")
    end

    def marked_deliverables
      Event.where(eventable_type: "Deliverable", action: "deliverable_marked").joins("INNER JOIN deliverables ON deliverables.id = events.eventable_id")
        .where(deliverables: { project_id: @projects }).group("deliverables.project_id").maximum(:occurred_on)
    end

    def wins
      Win.joins(WINS_REF).where(WINS_PROJECT.in(@projects.map(&:id))).group(WINS_PROJECT).maximum(:delivered_on)
    end

    def documents
      @documents ||= Artifact.joins("INNER JOIN json_each(artifacts.project_codes) AS linked").where("linked.value IN (?)", @projects.map(&:code))
        .group("linked.value").maximum(:occurred_on)
    end
end
