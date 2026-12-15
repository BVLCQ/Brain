# Tarefas (E-20; Brain 2's core.js V.todo, todoKpiHit and todoOverview): the owner's list as five columns, the strip
# of eight KPIs that also filter it, what others owe him with its age, and what he only watches. A KPI counts with the
# same predicate its filter shows cards by (`hit?`), so a number never disagrees with the cards under it. It reads one
# project, or all of them, and materialises everything it returns: the view never queries.
class Task::Board
  KPIS = %w[ abertas atrasadas vencem fazendo bloqueadas depois outros feitas ].freeze
  # The columns by Brain 2's `data-col` keys, left to right.
  COLUMNS = %w[ depois aberta fazendo aguardando fechada ].freeze
  # Done cards stay this many days, and `feitas` counts them (Brain 2's todoRecent).
  RECENT_DAYS = 14
  SOON_DAYS = 7
  # Brain 2's sortA: by due date, the undated last.
  UNDATED = "9999"

  # A card, keyed by Brain 2's action names. `status` is the effective one: `bloqueada` while a blocker is open.
  Card = Data.define(:id, :title, :owner, :list, :status, :open, :parked, :blocked, :due, :due_in, :overdue_days, :aging_days,
    :priority, :project, :closed)
  Column = Data.define(:key, :label, :cards)

  attr_reader :project

  def initialize(project: nil)
    @project = project && Project.find_node(project)
  end

  def columns
    COLUMNS.map do |key|
      Column.new(key:, label: I18n.t(key, scope: "tasks.board.columns"), cards: sorted(mine.select { column_of(it) == key }))
    end
  end

  # Each KPI's count: `outros` counts what others owe, the rest the owner's own list.
  def kpis
    KPIS.index_with { |key| key == "outros" ? waiting.size : mine.count { hit?(it, key) } }
  end

  def kpi_label(key)
    I18n.t(key, scope: "tasks.board.kpis")
  end

  # Brain 2's todoKpiHit: whether a card counts under a KPI, and so whether that KPI's filter shows it.
  def hit?(card, key)
    mine, active = card.list == "mine", card.open && !card.parked

    case key
    when "abertas" then mine && active
    when "atrasadas" then mine && active && card.overdue_days.positive?
    when "vencem" then mine && active && card.overdue_days.zero? && !!card.due_in&.between?(0, SOON_DAYS)
    when "fazendo" then mine && active && card.status == "fazendo"
    when "bloqueadas" then mine && active && held?(card)
    when "depois" then mine && card.open && card.parked
    when "outros" then card.list == "waiting" && card.open
    when "feitas" then mine && recently_closed?(card)
    else false
    end
  end

  # What others owe the owner (the waiting list, whoever owns it, L-21), the oldest first.
  def waiting
    @waiting ||= cards.select { hit?(it, "outros") }.sort_by { [ -it.aging_days, it.id ] }
  end

  def watching
    @watching ||= cards.select { it.list == "watching" && it.open }
  end

  def to_h
    { project: project&.code, columns: columns.map(&:to_h), kpis:, waiting: waiting.map(&:to_h), watching: watching.map(&:to_h) }
  end

  private
    def mine
      @mine ||= cards.select { it.list == "mine" }
    end

    # Brain 2's column predicates, in its order: put off, held, to do or doing, and done these 14 days.
    def column_of(card)
      if card.open && card.parked
        "depois"
      elsif card.open && held?(card)
        "aguardando"
      elsif card.open
        card.status
      elsif recently_closed?(card)
        "fechada"
      end
    end

    # Brain 2's isBlk: a blocker open, or waiting on someone.
    def held?(card)
      card.blocked || card.status.in?(%w[ bloqueada aguardando ])
    end

    def recently_closed?(card)
      card.status == "fechada" && card.closed.present? && card.closed >= Current.today - RECENT_DAYS
    end

    # By due date, the high priority first on the same day, then by code (allowed_differences.yml: board-sort-ties).
    def sorted(cards)
      cards.sort_by { [ it.due&.iso8601 || UNDATED, it.priority == "alta" ? 0 : 1, it.id ] }
    end

    def cards
      @cards ||= begin
        done = Task.where(status: "fechada").closed_since(Current.today - RECENT_DAYS)
        tasks = scoped(Task.active).includes(:owner, :project).to_a + scoped(done).includes(:owner, :project, :closure).to_a
        blocked = TaskBlock.where(blocked_id: tasks.map(&:id), blocker_id: Task.active.select(:id)).distinct.pluck(:blocked_id).to_set
        moved = Event.where(eventable_type: "Task", eventable_id: tasks.map(&:id)).group(:eventable_id).maximum(:occurred_on)

        tasks.map { card_of(it, blocked: it.open? && blocked.include?(it.id), last: moved[it.id] || it.opened_on) }
      end
    end

    def scoped(tasks)
      project ? tasks.where(project:) : tasks
    end

    def card_of(task, blocked:, last:)
      open, today = task.open?, Current.today

      Card.new(id: task.code, title: task.title, owner: task.owner.slug, list: task.list, status: blocked ? "bloqueada" : task.status,
        open:, parked: task.parked?, blocked:, due: task.due_on, due_in: (open && task.due_on) ? (task.due_on - today).to_i : nil,
        overdue_days: task.days_late, aging_days: open ? (today - last).to_i : nil, priority: task.priority, project: task.project&.code,
        closed: task.closed? ? task.closure&.closed_on : nil)
    end
end
