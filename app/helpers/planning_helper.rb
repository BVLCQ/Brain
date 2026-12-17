# Planejamento's and the goal page's words and marks (K-01): a node's computed progress as a ring or a bar with the
# declared value beside it, its health, a deliverable's state and due date, where a task stands, and the links that
# choose a branch of the tree. Every number here was computed by the model; these only word it.
module PlanningHelper
  DELIVERABLE_MARKS = { "feito" => [ "check-circle", "text-success" ], "cancelado" => [ "x-mark", "text-muted" ] }.freeze
  TASK_BADGES = { "bloqueada" => "badge-soft badge-warning", "waiting" => "badge-soft badge-info" }.freeze

  # The page's line: how big the plan is, and how many deliverables are late.
  def planning_purpose(totals)
    [ t("planning.show.purpose", count: totals[:goals], **totals.slice(:goals, :projects, :deliverables)),
      (t("planning.show.late", count: totals[:late]) if totals[:late].positive?), t("planning.show.computed") ].compact.join(" ")
  end

  # A computed percentage, or a dash while there is nothing to count.
  def planning_pct(pct)
    pct ? "#{pct}%" : t("planning.progress.none")
  end

  # A node's computed progress as a ring, coloured by its health; with nothing to count yet, a dash.
  def planning_ring(pct, level, title:, size: "2.75rem")
    tag.div planning_pct(pct),
      class: class_names("radial-progress shrink-0 text-xs", HomeHelper::HEALTH_RINGS.fetch(level, "text-muted")),
      style: "--value: #{pct || 0}; --size: #{size}; --thickness: 4px;", role: "progressbar",
      aria: { valuenow: pct || 0, valuemin: 0, valuemax: 100, label: t("planning.progress.of", node: title) }
  end

  def planning_health_badge(health)
    tag.span health.label, class: class_names("badge badge-soft badge-sm text-xs", HomeHelper::HEALTH_BADGES.fetch(health.level, "badge-ghost")),
      data: { health: health.level }
  end

  # What the owner declared, shown beside the computed progress and never in its place (K-01).
  def planning_declared(declared)
    declared ? t("planning.declared.value", pct: declared[:pct]) : t("planning.declared.none")
  end

  # How a structural change was approved (D-06): in the owner's own session, or relayed by an agent with his words.
  def planning_approval(approval)
    approval = approval.to_h.symbolize_keys

    if approval[:presence] == "agent"
      approval[:actor].present? ? t("planning.history.approved_relayed", actor: approval[:actor], quote: approval[:quote]) :
        t("planning.history.approved_relayed_unnamed", quote: approval[:quote])
    else
      t("planning.history.approved_in_session")
    end
  end

  # A deliverable's state as a mark with its name for screen readers: done, cancelled, in progress or not started.
  def planning_deliverable_mark(deliverable)
    label = t(deliverable.status, scope: "agent_text.statuses")

    if (name, colour = DELIVERABLE_MARKS[deliverable.status])
      icon name, label:, class: class_names("size-4 shrink-0", colour), data: { state: deliverable.status }
    else
      tag.span class: class_names("status shrink-0", "status-info": deliverable.status == "em-andamento"), role: "img",
        aria: { label: }, data: { state: deliverable.status }
    end
  end

  # When a deliverable is due: cancelled, undated, how late, or the day.
  def planning_deliverable_due(deliverable)
    if deliverable.status == "cancelado"
      tag.span t("agent_text.statuses.cancelado"), class: "text-xs text-muted"
    elsif deliverable.due.nil?
      tag.span t("planning.due.none"), class: "text-xs text-muted"
    elsif deliverable.overdue_days.positive?
      tag.span t("planning.due.late", count: deliverable.overdue_days), class: "text-xs text-error", data: { late: deliverable.overdue_days }
    else
      tag.span day_label(deliverable.due), class: "text-xs text-muted"
    end
  end

  # Where a task stands for the owner, as a chip: the column of his own list, or who owes it, or that he watches it.
  def planning_task_state(task)
    label = task.state == "waiting" ? t("planning.tasks.waiting", person: task.owner) : t(task.state, scope: "planning.tasks.states")
    tag.span label, class: class_names("badge badge-sm text-xs", TASK_BADGES.fetch(task.state, "badge-ghost"))
  end

  # When a task is due: undated, how late, today, tomorrow or the day; a date the agent suggested shows as such (U15).
  def planning_task_due(task)
    if task.due.nil?
      tag.span t("planning.due.none"), class: "text-xs text-muted"
    elsif task.overdue_days.positive?
      tag.span t("planning.due.late", count: task.overdue_days), class: "text-xs text-error"
    elsif task.due_suggested
      tag.span t("planning.due.suggested", day: planning_task_day(task.due)), class: "text-xs text-sug-date"
    else
      tag.span planning_task_day(task.due), class: "text-xs text-muted"
    end
  end

  # How a deliverable's tasks stand: done of all, and the late and blocked ones; or that it has none.
  def planning_task_pills(count)
    if count.total.zero?
      tag.span t("planning.tasks.none_short"), class: "badge badge-ghost badge-sm text-xs"
    else
      safe_join([
        tag.span(t("planning.tasks.done", count: count.total, done: count.done), class: "badge badge-ghost badge-sm text-xs"),
        (tag.span(t("planning.tasks.late", count: count.late), class: "badge badge-soft badge-error badge-sm text-xs") if count.late.positive?),
        (tag.span(t("planning.tasks.blocked", count: count.blocked), class: "badge badge-soft badge-warning badge-sm text-xs") if count.blocked.positive?)
      ].compact, " ")
    end
  end

  # The page that opens a branch: a goal's projects, a project's deliverables, or a deliverable's tasks.
  def planning_goal_branch_path(goal)
    planning_path(objetivo: goal.id)
  end

  # A document opened in the reader on one of its tabs (E-17).
  def planning_reader_path(file, tab)
    "#{Nav.record_path(file.id)}?#{{ aba: tab }.to_query}"
  end

  # A goal page's tab (pick B): Visão is the page itself.
  def planning_goal_tab_path(goal, tab)
    goal_path(goal.code, aba: (tab unless tab == GoalsController::TABS.first))
  end

  private
    def planning_task_day(date)
      if date == Current.today
        t("home.agenda.today")
      elsif date == Current.today + 1
        t("home.agenda.tomorrow")
      else
        day_label(date)
      end
    end
end
