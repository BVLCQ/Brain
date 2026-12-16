# Início's words and marks (E-08): a day as the owner reads it ("hoje", "amanhã", "sex 18/12"), how late a date is,
# and a goal's health as a coloured chip and ring. Every number here was computed by the Cockpit; these only word it.
module HomeHelper
  HEALTH_BADGES = { "em-risco" => "badge-warning", "travado" => "badge-error", "atencao" => "badge-warning", "em-dia" => "badge-success",
    "concluido" => "badge-success" }.freeze
  NUMBER_FILTERS = { mine_open: "abertas", mine_overdue: "atrasadas", waiting_open: "outros" }.freeze
  HEALTH_RINGS = { "em-risco" => "text-warning", "travado" => "text-error", "atencao" => "text-warning", "em-dia" => "text-success",
    "concluido" => "text-success" }.freeze

  # When an agenda item is due: how late, or today, tomorrow, or the day.
  def home_due(item)
    if item.overdue_days.positive?
      t("home.agenda.late", count: item.overdue_days)
    elsif item.date == Current.today
      t("home.agenda.today")
    elsif item.date == Current.today + 1
      t("home.agenda.tomorrow")
    else
      day_label(item.date)
    end
  end

  def home_status(status)
    t(status, scope: "agent_text.statuses")
  end

  def home_health_badge(goal)
    tag.span goal.health_label, class: class_names("badge badge-soft badge-sm text-xs", HEALTH_BADGES.fetch(goal.health, "badge-ghost"))
  end

  # The goal's computed progress as a ring; a goal with nothing to count yet shows a dash.
  def home_goal_ring(goal)
    tag.div goal.pct ? "#{goal.pct}%" : t("home.goals.no_progress"),
      class: class_names("radial-progress shrink-0 text-xs", HEALTH_RINGS.fetch(goal.health, "text-muted")),
      style: "--value: #{goal.pct || 0}; --size: 2.75rem; --thickness: 4px;", role: "progressbar",
      aria: { valuenow: goal.pct || 0, valuemin: 0, valuemax: 100, label: t("home.goals.progress", goal: goal.title) }
  end

  # A block an extension adds to Início (P2-12), in the Core's card. One whose template fails is reported and left out:
  # Início is the daily loop, and one extension never breaks it.
  def home_block(block)
    render "home/block", block:
  rescue ActionView::Template::Error => error
    Rails.error.report(error.cause || error, handled: true, context: { extension: block.extension, home_block: block.key })
    nil
  end

  # The page of an area of the nav registry (lib/nav.rb).
  def home_area_path(key)
    Nav.core_path(key)
  end

  # Tarefas, filtered by the number's own KPI (E-20: the full strip lives there, as filters).
  def home_number_path(key)
    "#{home_area_path("tarefas")}?#{{ filtro: NUMBER_FILTERS.fetch(key) }.to_query}"
  end

  # What a goal tile says under its title: the risk's reason when there is one, or else the deliverable to look at.
  def home_goal_line(goal)
    if goal.health_reason.present?
      goal.health_reason
    elsif (deliverable = goal.next)
      if deliverable.overdue_days.positive?
        t("home.goals.next_late", code: deliverable.id, title: deliverable.title, days: deliverable.overdue_days)
      elsif deliverable.due
        t("home.goals.next", code: deliverable.id, title: deliverable.title, day: day_label(deliverable.due))
      else
        t("home.goals.next_undated", code: deliverable.id, title: deliverable.title)
      end
    end
  end
end
