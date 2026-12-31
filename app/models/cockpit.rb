# Início, the Cockpit (E-08, E-20, K-03; Brain 2's model counts and _agenda, and the panel's V.home and homeGoals): the
# three headline numbers, what needs the owner, today and the next seven days, recent wins, the goals strip and
# today's brief. Every part is computed here and materialised, so the page renders without a query of its own.
class Cockpit
  # Only three numbers here; the full strip lives on Tarefas (E-20).
  NUMBERS = %i[ mine_open mine_overdue waiting_open ].freeze
  NEEDS = 5
  AGENDA_DAYS = 7
  WINS = 7
  WINS_DAYS = 30

  # An item of the review queue as Início shows it (ReviewQueue::Entry), open in full or in one line.
  Need = Data.define(:item, :expanded, :age_days, :path, :source_path)
  # Brain 2's agenda item. Focus blocks (`foco`) join with the focus extension.
  AgendaItem = Data.define(:date, :kind, :id, :title, :project, :overdue_days, :status)
  RecentWin = Data.define(:date, :kind, :id, :title, :result, :project)
  GoalTile = Data.define(:id, :title, :horizon, :pct, :health, :health_label, :health_reason, :next)
  # The deliverable a goal tile points to: the one late the longest, or else the next one due.
  NextDeliverable = Data.define(:id, :title, :due, :overdue_days)
  # A block an extension that is on adds to Início (spec/11 §3, P2-12): its title, its template, and what its `with`
  # answered for it. `unanswered` is one that asked for a change instead (Brain::Extensions::ChangeRefused).
  Block = Data.define(:key, :extension, :label, :template, :model, :unanswered)

  # The review queue the page's shell already read for its badge, so the page reads it once.
  def initialize(review_queue: nil)
    @review_queue = review_queue
  end

  # Minhas abertas (the owner's open tasks but the parked ones, Q-35), Minhas tarefas atrasadas, and Me devem: the open tasks on the
  # waiting list, whoever owns them. Each is what the filter of Tarefas it opens shows. Three of
  # Brain 2's fourteen counts (Counts), the page's own.
  def numbers
    Counts.new.slice(*NUMBERS)
  end

  def number_label(key)
    I18n.t(key, scope: "cockpit.numbers")
  end

  # The extensions' blocks, in the order they were turned on (P2-12). A block whose `with` answers nil has nothing to
  # show, one that asked for a change has its card, which says so, and any other that fails is reported and left out: Início is the daily
  # loop, and one extension never breaks it.
  def blocks
    Brain::Extensions.slots(:home_block).filter_map do |entry|
      with = entry.attributes[:with]
      model = Brain::Extensions.asking(entry.extension) { with.constantize.call } if with
      block_of(entry, model:) if with.nil? || model
    rescue StandardError => error
      Rails.error.report(error, handled: true, context: { extension: entry.extension, home_block: entry.key })
      block_of(entry, unanswered: true) if Brain::Extensions::ChangeRefused === error
    end
  end

  # The review queue's top five; the first one opens in full, with its gate (E-08).
  def needs_you
    review_queue.entries(review_queue.top(NEEDS)).each_with_index.map do |entry, index|
      Need.new(**entry.to_h, expanded: index.zero?)
    end
  end

  # How many items wait in the whole queue, beyond the five shown.
  def needs_total
    review_queue.total
  end

  # The kinds of it that could not be read (ReviewQueue#unread).
  def needs_unread
    review_queue.unread
  end

  # The owner's open tasks and the pending deliverables due by the seventh day, the late ones included, by date.
  def agenda
    horizon = Current.today + AGENDA_DAYS
    tasks = Task.active.mine.where(due_on: ..horizon).includes(:project).to_a
    blocked = Task.blocked.where(id: tasks.map(&:id)).pluck(:id).to_set

    items = tasks.map do |task|
      AgendaItem.new(date: task.due_on, kind: kind(:task), id: task.code, title: task.title, project: task.project&.code,
        overdue_days: task.days_late, status: blocked.include?(task.id) ? "bloqueada" : task.status)
    end
    items += Deliverable.pending.where(due_on: ..horizon).includes(:project).map do |deliverable|
      AgendaItem.new(date: deliverable.due_on, kind: kind(:deliverable), id: deliverable.code, title: deliverable.title,
        project: deliverable.project.code, overdue_days: deliverable.days_late, status: deliverable.state)
    end
    items.sort_by { [ it.date, it.id ] }
  end

  # The wins and the deliverables done in the last 30 days, the newest first; a deliverable a win names shows once, as
  # the win (Brain 2's Conquistas recentes).
  def recent_wins
    since = Current.today - WINS_DAYS
    wins = Win.where(delivered_on: since..).order(delivered_on: :desc, code: :desc).limit(WINS).with_projects.map do |win|
      RecentWin.new(date: win.delivered_on, kind: kind(:win), id: win.code, title: win.title,
        result: win.result.presence || I18n.t("wins.no_result"), project: win.project&.code)
    end
    done = Deliverable.where(state: "feito", done_on: since..).where.not(id: Win.where(ref_type: "Deliverable").select(:ref_id))
      .includes(:project).order(done_on: :desc, code: :desc).limit(WINS).map do |deliverable|
        RecentWin.new(date: deliverable.done_on, kind: kind(:deliverable), id: deliverable.code, title: deliverable.title, result: nil,
          project: deliverable.project.code)
      end

    (wins + done).each_with_index.sort_by { |win, index| [ -win.date.jd, index ] }.map(&:first).first(WINS)
  end

  # Each goal with its progress, its health and the deliverable to look at (Brain 2's homeGoals).
  def goals
    goals = Goal.includes(projects: :deliverables).sort_by(&:code_number)
    movement = Project::Movement.new(goals.flat_map(&:projects))

    goals.map do |goal|
      health = goal.health(movement:)
      GoalTile.new(id: goal.code, title: goal.title, horizon: goal.horizon_on, pct: goal.progress.pct, health: health.level,
        health_label: health.label, health_reason: health.reason, next: next_deliverable(goal))
    end
  end

  # Today's brief (K-03); none when the agent wrote none today.
  def brief
    Narrative.where(kind: "brief", written_on: Current.today).order(:id).last
  end

  # How many changes an agent or Auto-sync made alone today that still hold (D-03): the count on the link to "O que o
  # agente fez sozinho", which is the page's "em vigor". An undo that was itself undone gives the change back.
  def done_alone
    Event.undo_states(Event.done_alone.to_a).values.count { it != :undone }
  end

  def to_h
    { numbers:, needs_you:, needs_total:, agenda:, recent_wins:, goals:, brief:, done_alone: }
  end

  private
    def block_of(entry, model: nil, unanswered: false)
      Block.new(key: entry.key, extension: entry.extension, label: entry.attributes[:label], template: entry.attributes[:template], model:, unanswered:)
    end

    def review_queue
      @review_queue ||= ReviewQueue.new
    end

    def kind(key)
      I18n.t(key, scope: "timeline.kinds")
    end

    def next_deliverable(goal)
      if (deliverable = goal.plan_deliverables.select(&:pending?).min_by { [ -it.days_late, it.due_on&.iso8601 || "9" ] })
        NextDeliverable.new(id: deliverable.code, title: deliverable.title, due: deliverable.due_on, overdue_days: deliverable.days_late)
      end
    end
end
