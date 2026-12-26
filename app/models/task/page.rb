# A task's page (spec/04 §4 record pages; the owner's pick A of `tarefa`, with the timeline of D): every field, the
# people, the blockers both ways, the notes, how it closed or why it was dropped, the source, and its history from the
# events, oldest first. It loads all of it up front, in the same number of queries for any task, so the view never
# queries.
class Task::Page
  # A task on either side of a block: what it waits on, or what waits on it.
  Link = Data.define(:id, :title, :open, :list, :owner, :owner_name, :due)

  attr_reader :task

  def initialize(task)
    @task = Task.includes(:owner, :project, :deliverable, :closure, :duplicate_of, :people).find_by_code!(task.is_a?(Task) ? task.code : task)
  end

  # What this task waits on, the open ones first.
  def blocked_by
    @blocked_by ||= links_of(task.blocked_by)
  end

  # What waits on this task.
  def unblocks
    @unblocks ||= links_of(task.unblocks)
  end

  def blocked?
    task.open? && blocked_by.any?(&:open)
  end

  # Where it sits: `depois` while parked, `aguardando` while held (a blocker open, or waiting on someone), else its
  # status. The same words as the board's columns.
  def status
    if task.open? && task.parked?
      "depois"
    elsif blocked? || task.status == "aguardando"
      "aguardando"
    else
      task.status
    end
  end

  def notes
    @notes ||= task.notes.order(:created_at, :id).to_a
  end

  # The dates an agent proposed, which wait beside the owner's own (Task::Dueable#due_proposals): each asks its event for
  # the date, and one waits at a time.
  def due_proposals
    @due_proposals ||= task.open? ? task.due_proposals.to_a : []
  end

  # The step of the setup its link names, whose address alone becomes a link: any other text there may be anybody's.
  def step
    @step ||= Setup.new.at(task.link) if task.link&.start_with?(Setup::Step::PATH)
  end

  # Every event of the task, oldest first: the history the page tells.
  def history
    @history ||= Event.where(eventable_type: "Task", eventable_id: task.id).order(:created_at, :id).to_a
  end

  # Days since the last thing that happened to an open task (Task#age, read from the history already loaded).
  def age
    (Current.today - (history.map(&:occurred_on).max || task.opened_on)).to_i if task.open?
  end

  # The source's code when it is an original Brain holds, so that it opens in the reader (RecordsHelper#record_source).
  def held_sources
    @held_sources ||= Original.where(code: Codes.parse(task.source)).pluck(:code).to_set
  end

  def to_h
    { id: task.code, status:, age:, blocked_by: blocked_by.map(&:to_h), unblocks: unblocks.map(&:to_h), notes: notes.map(&:body),
      history: history.map(&:action) }
  end

  private
    def links_of(tasks)
      tasks.includes(:owner).sort_by { [ it.open? ? 0 : 1, it.code ] }.map do
        Link.new(id: it.code, title: it.title, open: it.open?, list: it.list, owner: it.owner.slug, owner_name: it.owner.name, due: it.due_on)
      end
    end
end
