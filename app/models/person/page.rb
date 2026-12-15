# A person's page (K-03; Brain 2's panel V.person): before talking to someone, what they owe the owner, with its age,
# what he owes them, and the decisions made together, over the person's row of Pessoas.
class Person::Page
  TaskLine = Data.define(:id, :title, :aging_days, :project)
  DecisionLine = Data.define(:id, :title, :date)

  attr_reader :person, :row

  def initialize(person)
    @person = person.is_a?(Person) ? person : Person.find_by!(slug: person.to_s)
    @row = People.new.find(@person.slug)
  end

  def owes_me
    task_lines(row.owes_me)
  end

  def i_owe
    task_lines(row.i_owe)
  end

  def decisions
    Decision.where(code: row.decisions).order(decided_on: :desc, code: :desc).map { DecisionLine.new(id: it.code, title: it.title, date: it.decided_on) }
  end

  def to_h
    row.to_h.merge(owes_me_lines: owes_me, i_owe_lines: i_owe, decision_lines: decisions)
  end

  private
    def task_lines(codes)
      tasks = Task.where(code: codes).includes(:project).order(:code).to_a
      moved = Event.where(eventable_type: "Task", eventable_id: tasks.map(&:id)).group(:eventable_id).maximum(:occurred_on)

      tasks.map do |task|
        TaskLine.new(id: task.code, title: task.title, aging_days: (Current.today - (moved[task.id] || task.opened_on)).to_i, project: task.project&.code)
      end
    end
end
