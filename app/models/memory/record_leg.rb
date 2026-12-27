# The record leg of routed recall (spec/05 §4, Brain 2's route.py `ledger_lines`): for a question about the records, up
# to LIMIT exact lines read from the database, each citing its record's code. It always runs, in every memory mode, and asks
# no provider.
#
# - A record the question names by its code.
# - Asked of the state of a thing or of somebody, only what has **all** it asks about: the open tasks and deliverables whose title
#   has every word said of the thing and that are of whoever it names, the soonest due first; then the projects and goals.
# - Asked of the state of nobody and nothing, anyone's: by their dates when it asks what is due, the last ones done when it asks that,
#   else what is late. A word it says in passing draws it closer when a record has it.
# - Of a question that only names somebody, their overdue tasks.
#
# What it asks about and Brain does not find gets nothing here, as does a question that is not about the records: somebody else's
# task is no answer, and the leg stays silent rather than guess (K-04).
class Memory::RecordLeg
  LIMIT = 3

  def initialize(question)
    @question = question
  end

  def parts(limit: LIMIT)
    return [] unless @question.record?

    parts = if @question.why == :code
      named
    elsif !@question.state?
      named + overdue.where(owner: @question.people).map { line(it) }
    elsif @question.general?
      (@question.subject.closest(asked_for.select { @question.about?(it.title, it.owner) }) || kept(general, limit)).map { line(it) }
    else
      found.map { line(it) } + nodes
    end
    parts.uniq(&:code).first(limit)
  end

  private
    def named = @question.codes.filter_map { record(it) }

    def general
      case @question.asks
      when :due then dated
      when :done then Task.where(status: "fechada").joins(:closure).includes(:owner).order("closures.closed_on DESC", id: :desc)
      else overdue
      end
    end

    # The first of these, without those the question says to leave out.
    def kept(tasks, limit)
      @question.leaves_out_any? ? tasks.lazy.reject { @question.leaves_out?(it.title, it.owner) }.first(limit) : tasks.limit(limit)
    end

    # The tasks and deliverables of all that a question of state asks about, the soonest due first. With no word of a thing they
    # are the tasks of whoever it names.
    def found
      records = asked_for.select { @question.about?(it.title, it.is_a?(Task) ? it.owner : it.project.owner) }
      @question.subject.closest(records) || records
    end

    def asked_for
      records = tasks.includes(:owner).to_a
      records += deliverables.includes(project: :owner).to_a unless @question.subject.empty?
      records.sort_by { [ it.due_on ? 0 : 1, it.due_on || Current.today, it.id ] }
    end

    def tasks
      case @question.asks
      when :due then dated
      when :which_late then overdue
      when :done then @question.subject.empty? ? Task.where.not(status: Task::OPEN_STATUSES) : Task.all
      else open
      end
    end

    def deliverables
      case @question.asks
      when :due then Deliverable.pending.where.not(due_on: nil)
      when :which_late then Deliverable.late
      when :done then Deliverable.all
      else Deliverable.pending
      end
    end

    # A date, or being late, is asked of one thing, so a project or goal must have every word of it. A state is also told of one
    # the question names with most of its words, as people name a project.
    def nodes
      return [] if @question.subject.empty? || @question.asks == :which_late

      about, others = [ Goal, Project ].flat_map { it.order(:id).to_a }.partition { @question.about?(it.title, it.try(:owner)) }
      about += others.select { it.code.in?(@question.codes) && @question.subject.mostly_in?(it.title) } if @question.asks.in?(%i[ open done ])
      about.map { plan_node(it) }
    end

    def record(code)
      if Codes::DELIVERABLE_SEQUENCE.match?(Codes.split(code).first)
        deliverable(Deliverable.find_by(code:))
      else
        case record = Memory::Question::RECORDS.fetch(Codes.split(code).first).constantize.find_by(code:)
        when Task then task(record)
        when Decision then decision(record)
        when Goal, Project then plan_node(record)
        when Win then win(record)
        when Proposal then proposal(record)
        when ::Question then asked(record)
        end
      end
    end

    def task(task)
      due = I18n.t("memory.record.due", on: task.due_on.iso8601) if task.due_on
      part task, I18n.t("memory.record.task", title: task.title, status: task.status, due:, owner: task.owner.slug)
    end

    def decision(decision)
      part decision, I18n.t("memory.record.decision", title: decision.title, status: decision.status, on: decision.decided_on.iso8601)
    end

    def plan_node(node)
      progress = node.progress.pct&.then { I18n.t("memory.record.progress", pct: it) } || I18n.t("memory.record.no_progress")
      part node, I18n.t("memory.record.plan_node", title: node.title, status: node.status, horizon: horizon(node), progress:)
    end

    # By when a goal is wanted, for a question that asks for a date.
    def horizon(node)
      I18n.t("memory.record.horizon", on: node.horizon_on.iso8601) if @question.due? && node.is_a?(Goal) && node.horizon_on
    end

    def deliverable(deliverable)
      if deliverable
        due = I18n.t("memory.record.due", on: deliverable.due_on.iso8601) if deliverable.due_on
        part deliverable, I18n.t("memory.record.deliverable", title: deliverable.title, state: deliverable.state, due:)
      end
    end

    def win(win)
      part win, I18n.t("memory.record.win", title: win.title, on: win.delivered_on.iso8601)
    end

    def proposal(proposal)
      part proposal, I18n.t("memory.record.proposal", summary: proposal.summary, status: proposal.status)
    end

    def asked(question)
      part question, I18n.t("memory.record.question", text: question.text, status: question.status)
    end

    # The open tasks nobody parked, those with a date, the soonest due first, and those past it.
    def open = Task.active.where(parked: false)
    def dated = open.where.not(due_on: nil).includes(:owner).order(:due_on, :id)
    def overdue = dated.where(due_on: ...Current.today)

    # Each line names its owner and its date, so nobody's task is read as another's.
    def line(record)
      if record.is_a?(Deliverable)
        deliverable(record)
      elsif record.open? && record.due_on && record.due_on < Current.today
        part record, I18n.t("memory.record.overdue", title: record.title, on: record.due_on.iso8601, owner: record.owner.slug)
      else
        task(record)
      end
    end

    # A record's own provenance labels its line; a plan node, which the owner writes, is his declaration.
    def part(record, excerpt)
      Memory::Recall::Part.new(leg: "record", code: record.code, label: "[#{record.try(:prov).presence || "declarado"}]", excerpt:)
    end
end
