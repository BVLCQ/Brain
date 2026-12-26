# Pular on a step that carries what only the owner knows (U6): never silent, it leaves one task of his, found by the step's
# address in its `link` and by who opened it: he did, by this button. A task an agent opened, or he himself, with the same
# address in its link is not the skip's, so doing the step never closes it. While that task is open a second press, or a second tab, finds it; doing the step closes it, with
# what he wrote there as its documents. Pular after that opens a new one.
class Setup::Skip
  # What the event of a task this button opens says of where it came from.
  SOURCE = "configuração: pular"

  # The open tasks that skipping these steps left, each under its step's address.
  def self.tasks(steps)
    open_at(steps.select(&:skippable?).map(&:path)).index_by(&:link)
  end

  # The oldest last, so it is the one `index_by` keeps.
  def self.open_at(paths)
    opened = Event.where(eventable_type: "Task", action: "task_opened", presence: "owner", source: SOURCE)
    Task.active.where(link: paths, id: opened.select(:eventable_id)).order(id: :desc)
  end

  attr_reader :step

  def initialize(step)
    @step = step
  end

  # Answers the step's task, the one waiting or a new one. A closed task or another's with the same words is no reason to
  # refuse it, as it would be for a task he writes (G-08): the button said which task it makes.
  def open
    raise Brain::Error::Validation.new(I18n.t("setup.skips.no_owner"), field: "step") unless Person.exists?(owner: true)

    Task.transaction do
      waiting.last || Task.open(title: step.skipping, list: "mine", link: step.path, origin: I18n.t("setup.skips.origin"), not_duplicate_of: alike, source: SOURCE)
    end
  end

  # The step was done: what skipping it left is closed, with the newest documents a close takes. Answers those tasks.
  def settle(documents: [])
    Task.transaction do
      waiting.each { it.close(how: I18n.t("setup.skips.done", step: step.name), documents: documents.last(Task::Closeable::DOCUMENTS_MAX)) }
    end
  end

  private
    # Asked again at each write, past the request's own answer: another tab may have written since (pitfall 102).
    def waiting
      Task.uncached { self.class.open_at(step.path).to_a }
    end

    def alike
      Task.similar({ title: step.skipping, link: step.path }, threshold: Task::Similarity::STRONG, limit: nil).pluck(:code)
    end
end
