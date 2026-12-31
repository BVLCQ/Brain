# Tarefas' words (E-20, G-10, U15): where a KPI card and the view toggle lead, a due date as the owner reads it (late in
# red, a suggested date in its own colour, a parked task with no urgency), how long an open task has waited, where a
# task sits, and a task's history line. Every number here was computed by Task::Board or Task::Page; these only word it.
module TasksHelper
  # Tarefas with the filters and the view given, the other kept; an empty one leaves the address. The filters are the KPIs' keys, so
  # their comma stays readable.
  def tasks_page_path(filters: @board.filters, view: @view)
    query = { filtro: filters.join(","), vista: (view unless view == TasksController::VIEWS.first) }.compact_blank
    query.any? ? "#{tasks_path}?#{query.to_query.gsub("%2C", ",")}" : tasks_path
  end

  # A KPI card adds its filter to the chosen ones, or takes it out (P-29). The strip's order, whatever the order of the presses, so one
  # choice has one address.
  def tasks_kpi_path(key)
    chosen = @board.filters
    tasks_page_path(filters: chosen.include?(key) ? chosen.without(key) : Task::Board::KPIS & [ *chosen, key ])
  end

  # When a card or a task is due: late in red, a suggested date in its own colour with "sugerido" (U15), a parked task's
  # date with no urgency, or no due at all.
  def tasks_due(due:, overdue_days:, suggested:, parked: false)
    if overdue_days.positive?
      tag.span t("tasks.due.late", count: overdue_days), class: "text-error"
    elsif due.nil?
      tag.span t("tasks.due.none"), class: "text-muted"
    elsif suggested
      tag.span t("tasks.due.suggested", day: day_label(due)), class: "text-sug-date"
    elsif parked
      tag.span day_label(due), class: "text-muted"
    else
      safe_join([ day_label(due), tag.span(" · #{relative_day(due)}", class: "text-muted") ])
    end
  end

  # A card's due, or the day it was done for a card in Feita.
  def tasks_card_due(card)
    if card.closed
      tag.span t("tasks.due.closed", day: day_label(card.closed)), class: "text-muted"
    else
      tasks_due(due: card.due, overdue_days: card.overdue_days, suggested: card.due_suggested, parked: card.parked)
    end
  end

  # How long an open task has gone with nothing happening to it (Brain 2's aging_days).
  def tasks_age(days)
    if days
      days.zero? ? t("tasks.age.today") : t("tasks.age.days", count: days)
    end
  end

  # 90 → "1h30", 45 → "45 min".
  def tasks_effort(minutes)
    if minutes.nil?
      t("tasks.effort.none")
    elsif (hours = minutes / 60).positive?
      rest = minutes % 60
      rest.zero? ? t("tasks.effort.hours", hours:) : t("tasks.effort.hours_minutes", hours:, minutes: format("%02d", rest))
    else
      t("tasks.effort.minutes", minutes:)
    end
  end

  # Where a task sits, in the board's words: its list, its column (or, off the owner's list, only whether it closed),
  # what holds it and its project.
  def tasks_where(page)
    task = page.task
    blockers = page.blocked_by.select(&:open).map(&:id)

    [ t(task.list, scope: "tasks.lists"), (tasks_status(page.status) if task.list == "mine" || !task.open?),
      (t("tasks.show.blocked_by", codes: blockers.join(", ")) if page.blocked?),
      (t("tasks.show.in_project", code: task.project.code) if task.project) ].compact.join(" · ")
  end

  def tasks_status(status)
    t(status, scope: "tasks.statuses")
  end

  # What an entry says beyond its line, in the owner's words: the note, the reason, how it closed, the new due date,
  # the blocker or the person. Each value is data and goes through Rails' escaping.
  def tasks_history_detail(event)
    return tasks_brain2_detail(event.particulars.dig("v2", "data")) if event.action.in?(Brain2::History::ACTIONS)

    particulars = event.particulars
    due = particulars.dig("after", "due_on")

    [ particulars["note"], particulars["reason"], particulars.values_at("how", "outcome").compact_blank.join(" · ").presence,
      (t("tasks.show.history.due", day: day_label(due.to_date)) if due.present?),
      (t("tasks.show.history.blocked_by", code: particulars["blocked_by"]) if particulars["blocked_by"].present?),
      (t("tasks.show.history.person", person: particulars["person"]) if particulars["person"].present?) ].compact_blank.first
  end

  # All that a Brain 2 event says in words (Brain2::History): its record keeps the last of each alone, and none of a reopening's.
  def tasks_brain2_detail(data)
    data.to_h.values_at("note", "reason", "how", "outcome", "due_reason", "due_none_reason").compact_blank.join(" · ").presence
  end

  # A note as it was written: the owner's and Brain's own as they are, anyone else's in quotes, so an agent's words are never taken for his.
  def tasks_note_body(note)
    note.author.in?(%w[ owner system ]) ? note.body : "“#{note.body}”"
  end

  # Who wrote a note, and on what day.
  def tasks_note_by(note)
    "#{t(note.author, scope: "tasks.show.notes.by")} · #{day_label(note.created_at.in_time_zone(Current.zone).to_date)}"
  end

  # When an entry happened: the day, with the time it was recorded when that was the same day (a fact recorded later
  # keeps the day it happened, C-05).
  def tasks_history_time(event)
    at = event.created_at.in_time_zone(Current.zone)
    at.to_date == event.occurred_on ? "#{day_label(event.occurred_on)} #{at.strftime("%H:%M")}" : day_label(event.occurred_on)
  end
end
