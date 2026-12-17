# The record leg of routed recall (spec/05 §4, Brain 2's route.py `ledger_lines`): for a question about the records, up
# to LIMIT exact lines read from the database, each citing its record's code. First the records the question names, then
# the overdue tasks of the people it names, then, when it names no record, the overdue tasks of anyone. It always runs,
# in every memory mode, and asks no provider. A question that is not about the records gets nothing here: the leg stays
# silent rather than guess.
class Memory::RecordLeg
  LIMIT = 3

  def initialize(question)
    @question = question
  end

  def parts(limit: LIMIT)
    return [] unless @question.record?

    parts = @question.codes.first(limit).filter_map { named(it) }
    parts += overdue(owners: @question.people, limit: limit - parts.size) if parts.size < limit && @question.people.any?
    parts += overdue(limit: limit - parts.size) if parts.size < limit && @question.codes.empty?
    parts.uniq(&:code).first(limit)
  end

  private
    def named(code)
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
      part node, I18n.t("memory.record.plan_node", title: node.title, status: node.status, progress:)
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

    # The open tasks past their due date that nobody parked, the oldest due first: of these people, or of anyone. Each
    # line names its owner, so anyone's task filling a question about a person is never read as that person's.
    def overdue(owners: nil, limit:)
      return [] unless limit.positive?

      tasks = Task.active.where(parked: false).where(due_on: ...Current.today).includes(:owner).order(:due_on, :id)
      tasks = tasks.where(owner: owners) if owners
      tasks.limit(limit).map { part it, I18n.t("memory.record.overdue", title: it.title, on: it.due_on.iso8601, owner: it.owner.slug) }
    end

    # A record's own provenance labels its line; a plan node, which the owner writes, is his declaration.
    def part(record, excerpt)
      Memory::Recall::Part.new(leg: "record", code: record.code, label: "[#{record.try(:prov).presence || "declarado"}]", excerpt:)
    end
end
