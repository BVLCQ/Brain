# Tarefas (E-20; Brain 2's core.js V.todo, todoKpiHit and todoOverview): the owner's list as five columns, the strip
# of eight KPIs that also filter it, what others owe him with its age, and what he only watches. A KPI counts with the
# same predicate its filter shows cards by (`hit?`), so a number never disagrees with the cards under it. It reads one
# project, or all of them, filtered by any of the KPIs or by none, and materialises everything it returns: the view never queries.
class Task::Board
  KPIS = %w[ abertas atrasadas vencem fazendo bloqueadas depois outros feitas ].freeze
  # The columns by Brain 2's `data-col` keys, left to right.
  COLUMNS = %w[ depois aberta fazendo aguardando fechada ].freeze
  # Done cards stay this many days, and `feitas` counts them (Brain 2's todoRecent).
  RECENT_DAYS = 14
  SOON_DAYS = 7
  # Brain 2's sortA: by due date, the undated last.
  UNDATED = "9999"

  # A card, keyed by Brain 2's action names. `status` is the effective one: `bloqueada` while a blocker is open, and
  # `blocked_by` names those open blockers. A suggested due (`due_suggested`) shows in its own colour until the owner
  # confirms it (U15); `effort` is in minutes.
  Card = Data.define(:id, :title, :owner, :owner_name, :list, :status, :open, :parked, :blocked, :blocked_by, :due, :due_suggested,
    :due_in, :overdue_days, :aging_days, :priority, :effort, :project, :closed)
  Column = Data.define(:key, :label, :cards)

  attr_reader :project, :filters

  # `filters` are the strip's cards the owner chose, as the address says them ("vencem,fazendo") or as a list. They add up
  # (P-29): a task shows when any of them counts it. What is not one of the KPIS is left out, and none shows everything.
  def initialize(project: nil, filters: nil)
    @project = project && Project.find_node(project)
    @filters = KPIS & Array(filters).flat_map { it.to_s.split(",") }
  end

  # The owner's cards by column, only those a chosen KPI counts when there is one.
  def columns
    COLUMNS.map do |key|
      Column.new(key:, label: I18n.t(key, scope: "tasks.board.columns"), cards: sorted(mine.select { column_of(it) == key && shown?(it) }))
    end
  end

  # Each KPI's count, over everything whatever is chosen: `outros` counts what others owe, the rest the owner's own list.
  def kpis
    KPIS.index_with { |key| key == "outros" ? waiting.size : mine.count { hit?(it, key) } }
  end

  # Which parts of the page the filters keep: the board (`columns`), what others owe (`waiting`) and what the owner
  # watches (`watching`). `outros` keeps what others owe, any other KPI the board, and no filter keeps all three.
  def shows?(part)
    case part
    when :columns then filters.empty? || filters.without("outros").any?
    when :waiting then filters.empty? || filters.include?("outros")
    when :watching then filters.empty?
    else false
    end
  end

  # The columns a card moves to with its ← and →: the one before, and the one after unless that is Feita, which Concluir
  # (✓) reaches because closing says how. A done card moves by reopening instead, so it has neither.
  def self.neighbours(column)
    return [ nil, nil ] if column == "fechada"

    index = COLUMNS.index(column)
    [ (COLUMNS[index - 1] if index.positive?), COLUMNS[index + 1].then { it unless it == "fechada" } ]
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
    { project: project&.code, filters:, columns: columns.map(&:to_h), kpis:, waiting: waiting.map(&:to_h), watching: watching.map(&:to_h) }
  end

  private
    def mine
      @mine ||= cards.select { it.list == "mine" }
    end

    def shown?(card)
      filters.empty? || filters.any? { hit?(card, it) }
    end

    # Brain 2's column predicates, in its order: put off, held, to do or doing (the model's, Task::Movable, which a move
    # reads too), and done these 14 days.
    def column_of(card)
      if card.open
        Task.column_for(parked: card.parked, blocked: card.blocked, status: card.status)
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
        blockers = TaskBlock.joins(:blocker).merge(Task.active).where(blocked_id: tasks.map(&:id)).order("tasks.code")
          .pluck(:blocked_id, "tasks.code").group_by(&:first).transform_values { it.map(&:last) }
        moved = Event.where(eventable_type: "Task", eventable_id: tasks.map(&:id)).group(:eventable_id).maximum(:occurred_on)

        tasks.map { card_of(it, blocked_by: it.open? ? blockers.fetch(it.id, []) : [], last: moved[it.id] || it.opened_on) }
      end
    end

    def scoped(tasks)
      project ? tasks.where(project:) : tasks
    end

    def card_of(task, blocked_by:, last:)
      open, today, blocked = task.open?, Current.today, blocked_by.any?

      Card.new(id: task.code, title: task.title, owner: task.owner.slug, owner_name: task.owner.name, list: task.list,
        status: blocked ? "bloqueada" : task.status, open:, parked: task.parked?, blocked:, blocked_by:, due: task.due_on,
        due_suggested: open && task.due_on.present? && task.due_suggested?, due_in: (open && task.due_on) ? (task.due_on - today).to_i : nil,
        overdue_days: task.days_late, aging_days: open ? (today - last).to_i : nil, priority: task.priority, effort: task.effort_minutes,
        project: task.project&.code, closed: task.closed? ? task.closure&.closed_on : nil)
    end
end
