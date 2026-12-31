# A person's page (K-03; Brain 2's panel V.person; the owner's pick D of `pessoa`): before talking to someone, what they
# owe the owner, with its age and due date, what he owes them, the decisions made together, their projects and the
# latest documents that cite them, over the person's row of Pessoas. The number of queries is the same for anyone.
class Person::Page
  DOCUMENTS = 5

  TaskLine = Data.define(:id, :title, :aging_days, :project, :due_on, :due_suggested, :days_late)
  DecisionLine = Data.define(:id, :title, :date, :status, :prov)
  ProjectLine = Data.define(:id, :title)
  DocumentLine = Data.define(:id, :title, :kind, :date)

  attr_reader :person, :row

  def initialize(person)
    @person = person.is_a?(Person) ? person : Person.find_by!(slug: person.to_s)
    @row = People.new(only: @person).find(@person.slug)
  end

  def owes_me
    task_lines(row.owes_me)
  end

  def i_owe
    task_lines(row.i_owe)
  end

  def decisions
    Decision.where(code: row.decisions).order(decided_on: :desc, code: :desc).map do
      DecisionLine.new(id: it.code, title: it.title, date: it.decided_on, status: it.status, prov: it.prov)
    end
  end

  # The projects of the person's row, in its order.
  def projects
    titles = Project.where(code: row.projects).pluck(:code, :title).to_h
    row.projects.filter_map { ProjectLine.new(id: it, title: titles[it]) if titles.key?(it) }
  end

  # The latest documents that cite the person, the newest first.
  def documents
    Artifact.joins(:original).where(originals: { code: row.artifacts.first(DOCUMENTS) }).includes(:original).order(occurred_on: :desc, id: :asc)
      .map { DocumentLine.new(id: it.original.code, title: it.title, kind: it.kind, date: it.occurred_on) }
  end

  def to_h
    row.to_h.merge(owes_me_lines: owes_me, i_owe_lines: i_owe, decision_lines: decisions)
  end

  private
    def task_lines(codes)
      tasks = Task.where(code: codes).includes(:project).order(:code).to_a
      moved = Event.where(eventable_type: "Task", eventable_id: tasks.map(&:id)).group(:eventable_id).maximum(:occurred_on)

      tasks.map do |task|
        TaskLine.new(id: task.code, title: task.title, aging_days: (Current.today - (moved[task.id] || task.opened_on)).to_i,
          project: task.project&.code, due_on: task.due_on, due_suggested: task.due_suggested?, days_late: task.days_late)
      end
    end
end
