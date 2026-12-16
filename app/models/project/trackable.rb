# How a project is doing (Brain 2's model.project_health and project_activity, K-01): its health with the reason,
# its late deliverables, the next one due, and the last day anything moved. All computed, never input.
module Project::Trackable
  extend ActiveSupport::Concern

  # A project idle this long, with open work, is stuck (Brain 2's views.stale_project_days).
  STALE_DAYS = 14
  # A deliverable due this soon asks for attention.
  SOON_DAYS = 7
  INACTIVE_LEVELS = { "congelado" => "congelado", "depois" => "depois", "finalizado" => "fechado" }.freeze

  # The first rule that holds, in Brain 2's order: not active; every deliverable done; a deliverable late; a task of
  # the owner's late; nothing moved for too long; a deliverable due soon; on track. A reader that already knows the last
  # activity passes it.
  def health(last = last_activity_on)
    today = Current.today

    if status != "ativo"
      health_of INACTIVE_LEVELS.fetch(status), :inactive, status:
    elsif progress.complete?
      health_of "concluido", :complete
    elsif (late = pending_deliverables.select(&:late?).min_by(&:due_on))
      health_of "em-risco", :deliverable_late, code: late.code, days: late.days_late, title: late.title
    elsif (task = owners_late_tasks.max_by(&:days_late))
      health_of "em-risco", :task_late, code: task.code, days: task.days_late
    elsif stuck?(idle = last && (today - last).to_i)
      idle ? health_of("travado", :idle, days: idle) : health_of("travado", :no_activity)
    elsif (soon = pending_deliverables.select { it.due_on && it.due_in <= SOON_DAYS }.min_by(&:due_on))
      soon.due_in.zero? ? health_of("atencao", :due_today, code: soon.code) : health_of("atencao", :due_soon, code: soon.code, days: soon.due_in)
    elsif last
      health_of "em-dia", :last_activity, date: last.strftime("%d/%m")
    else
      health_of "em-dia", :no_due_soon
    end
  end

  def late_deliverables
    pending_deliverables.select(&:late?).sort_by(&:due_on)
  end

  def next_due
    pending_deliverables.select(&:due_on).min_by(&:due_on)
  end

  # The last day something happened in the project: its tasks (and their deliverables'), decisions, documents, wins,
  # and deliverables marked.
  def last_activity_on
    [
      tasks.maximum(:opened_on), Event.where(eventable_type: "Task", eventable_id: tasks.select(:id)).maximum(:occurred_on),
      decisions.maximum(:decided_on), Artifact.of_project(code).maximum(:occurred_on),
      Event.where(eventable_type: "Deliverable", eventable_id: deliverables.select(:id), action: "deliverable_marked").maximum(:occurred_on),
      wins_in_project.maximum(:delivered_on)
    ].compact.max
  end

  # The wins in the project: on it, on one of its deliverables, or on one of its tasks.
  def wins_in_project
    Win.where(ref: self).or(Win.where(ref_type: "Deliverable", ref_id: deliverables.select(:id)))
      .or(Win.where(ref_type: "Task", ref_id: tasks.select(:id)))
  end

  private
    def health_of(level, reason, **interpolations)
      Health.new(level:, reason: I18n.t(reason, scope: "planning.health.reasons", **interpolations))
    end

    def pending_deliverables
      plan_deliverables.select(&:pending?)
    end

    # Brain 2 counts the tasks whose owner is the Brain's owner, whatever their list; before the owner's record exists
    # (a fresh install) there are none.
    def owners_late_tasks
      if (owner = Person.find_by(owner: true))
        tasks.where(owner:).late.order(:code).to_a
      else
        []
      end
    end

    def stuck?(idle)
      (idle.nil? || idle > STALE_DAYS) && (pending_deliverables.any? || tasks.active.exists?)
    end
end
