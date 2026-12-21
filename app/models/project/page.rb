# A project's page (K-01, L-05; Brain 2's model.build, per project): its deliverables with their lateness, decisions,
# tasks by list with the last closed ones, the people in it and their roles, its documents, its timeline, the last day
# anything moved, its health and the next deliverable due. Keys are Brain 2's (`to_h`).
class Project::Page
  CLOSED_SHOWN = 15
  ARTIFACTS_SHOWN = 20

  Member = Data.define(:id, :name, :roles, :count)
  Entry = Data.define(:date, :kind, :id, :title, :who)

  attr_reader :project

  def initialize(project)
    @project = Project.find_node(project)
  end

  def deliverables
    files = PlanningTree.file_counts(project.plan_deliverables)
    project.plan_deliverables.map { PlanningTree.deliverable_node(it, file_count: files.fetch(it.code, 0)) }
  end

  def decisions
    decision_records.map(&:code)
  end

  # The open tasks by list, in code order, and the last closed or dropped ones, the latest first.
  def actions
    open = tasks.select(&:open?)
    Task::LISTS.to_h { |list| [ list.to_sym, open.select { it.list == list }.map(&:code) ] }
      .merge(closed: closed_tasks.first(CLOSED_SHOWN).map(&:code))
  end

  # Everyone the project touches, with each role they play in it, the most involved first.
  def people
    members = {}
    role = ->(person, key) do
      member = members[person.slug] ||= Member.new(id: person.slug, name: person.name, roles: [], count: 0)
      members[person.slug] = member.with(count: member.count + 1, roles: member.roles | [ I18n.t(key, scope: "planning.roles") ])
    end

    tasks.each do |task|
      role.(task.owner, :task_owner)
      task.people.each { role.(it, :involved) }
    end
    decision_records.each { |decision| decision.decided_by.each { role.(it, :decided) } }
    artifact_records.each { |artifact| artifact.people.each { role.(it, :cited) } }
    role.(project.owner, :project_owner) if project.owner

    members.values.each_with_index.sort_by { |member, index| [ -member.count, index ] }.map(&:first)
  end

  # The originals of its documents, the newest first.
  def artifacts
    artifact_records.first(ARTIFACTS_SHOWN).map { it.original.code }
  end

  # Its story, the newest first: meetings, decisions, wins, deliverables done, and tasks opened, closed and dropped.
  def timeline
    entries = artifact_records.select { it.kind == "reuniao" }.map { entry(it.occurred_on, :meeting, it.original.code, it.title) }
    entries += decision_records.map { entry(it.decided_on, :decision, it.code, it.title, who: it.decided_by.map(&:name).join(", ")) }
    entries += project.wins_in_project.map { entry(it.delivered_on, :win, it.code, it.title) }
    entries += project.plan_deliverables.select(&:done?).map { entry(it.done_on, :deliverable, it.code, it.title) }
    tasks.each do |task|
      entries << entry(task.opened_on, :task_opened, task.code, task.title, who: task.owner.name)
      entries << entry(closed_on[task.id], task.closed? ? :task_closed : :task_dropped, task.code, task.title, who: task.owner.name) unless task.open?
    end

    newest_first(entries.select(&:date))
  end

  def last_activity
    @last_activity ||= project.last_activity_on
  end

  def health
    project.health(last_activity)
  end

  def to_h
    { id: project.code, title: project.title, goal: project.goal.code, goal_title: project.goal.title, status: project.status,
      owner: project.owner&.slug, progress: project.progress, declared: PlanningTree.declared(project), deliverables:, decisions:,
      actions:, people:, artifacts:, timeline:, last_activity:, health:, next_due: }
  end

  delegate :progress, to: :project

  def goal
    project.goal.code
  end

  def goal_title
    project.goal.title
  end

  def next_due
    PlanningTree.next_due(project)
  end

  private
    def tasks
      @tasks ||= project.tasks.includes(:owner, :people, :closure).order(:code).to_a
    end

    def decision_records
      @decision_records ||= project.decisions.includes(:decided_by).order(decided_on: :desc, code: :desc).to_a
    end

    def artifact_records
      @artifact_records ||= Artifact.of_project(project.code).includes(:original, :people).order(occurred_on: :desc, id: :asc).to_a
    end

    # The day each task closed, or was dropped (Brain 2 dates both as `closed`).
    def closed_on
      @closed_on ||= begin
        dropped = Event.where(eventable_type: "Task", eventable_id: tasks.select(&:dropped?).map(&:id), action: %w[ task_dropped v2_action_dropped ])
          .group(:eventable_id).maximum(:occurred_on)
        tasks.reject(&:open?).to_h { [ it.id, it.closed? ? it.closure&.closed_on : dropped[it.id] ] }
      end
    end

    def closed_tasks
      tasks.reject(&:open?).each_with_index.sort_by { |task, index| [ -(closed_on[task.id]&.jd || 0), index ] }.map(&:first)
    end

    # By date and code, the newest first; entries alike keep their order (Python's stable reverse sort).
    def newest_first(entries)
      entries.each_with_index.sort { |(a, i), (b, j)| ([ b.date, b.id ] <=> [ a.date, a.id ]).nonzero? || i <=> j }.map(&:first)
    end

    def entry(date, kind, id, title, who: nil)
      Entry.new(date:, kind: I18n.t(kind, scope: "timeline.kinds"), id:, title:, who:)
    end
end
