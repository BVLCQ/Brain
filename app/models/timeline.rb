# Linha do tempo (K-03; Brain 2's model._timeline): what happened in the last 90 days, the newest first (wins,
# deliverables done, decisions, plan changes, meetings and the owner's closed tasks), and what is due in the next 45,
# the late included, the oldest first (pending deliverables and the owner's open tasks). Keys are Brain 2's, and the
# people each past item names, by slug, for the page's person filter: who made a decision, who a meeting cites, and the
# owner with whoever a closed task involves. Before the owner's record exists (a fresh install) no task is his.
class Timeline
  BACK_DAYS = 90
  AHEAD_DAYS = 45

  Past = Data.define(:date, :kind, :id, :title, :project, :who, :people)
  Future = Data.define(:date, :kind, :id, :title, :project, :overdue)

  def back
    Current.today - BACK_DAYS
  end

  def ahead
    Current.today + AHEAD_DAYS
  end

  def past
    window = back..Current.today
    items = Win.where(delivered_on: window).with_projects.map { past_item(it.delivered_on, :win, it.code, it.title, it.project&.code) }
    items += Deliverable.where(state: "feito", done_on: window).includes(:project).map { past_item(it.done_on, :deliverable, it.code, it.title, it.project.code) }
    items += Decision.where(decided_on: window).includes(:decided_by, :project).map do |decision|
      past_item(decision.decided_on, :decision, decision.code, decision.title, decision.project&.code, who: decision.decided_by.map(&:name).join(", "),
        people: decision.decided_by.map(&:slug))
    end
    items += PlanChange.where(changed_on: window).map { past_item(it.changed_on, :plan, "plan-#{it.id}", it.diff, nil) }
    items += Artifact.where(kind: "reuniao", occurred_on: window).includes(:original, :people).map do |meeting|
      past_item(meeting.occurred_on, :meeting, meeting.original.code, meeting.title, meeting.project_codes.first, people: meeting.people.map(&:slug))
    end
    if (owner = Person.find_by(owner: true))
      items += Task.where(status: "fechada", owner:).joins(:closure).where(closures: { closed_on: window })
        .includes(:closure, :project, :owner, involvements: :person).map do |task|
          past_item(task.closure.closed_on, :task_closed, task.code, task.title, task.project&.code,
            people: [ task.owner, *task.involvements.map(&:person) ].map(&:slug))
        end
    end

    items.sort_by { [ it.date, it.id ] }.reverse
  end

  def future
    items = Deliverable.pending.where(due_on: ..ahead).includes(:project).map do |deliverable|
      Future.new(date: deliverable.due_on, kind: kind(:deliverable), id: deliverable.code, title: deliverable.title, project: deliverable.project.code,
        overdue: deliverable.late?)
    end
    if (owner = Person.find_by(owner: true))
      items += Task.active.where(owner:, due_on: ..ahead).includes(:project).map do |task|
        Future.new(date: task.due_on, kind: kind(:task), id: task.code, title: task.title, project: task.project&.code, overdue: task.late?)
      end
    end

    items.sort_by { [ it.date, it.id ] }
  end

  def to_h
    { past:, future:, back:, ahead: }
  end

  private
    def past_item(date, kind, id, title, project, who: nil, people: [])
      Past.new(date:, kind: kind(kind), id:, title:, project:, who:, people: people.uniq.sort)
    end

    def kind(key)
      I18n.t(key, scope: "timeline.kinds")
    end
end
