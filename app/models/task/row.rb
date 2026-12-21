# One task as Brain 2's model.action (its view model's `actions[]`), for the reads that answer a task whole
# (`brain_actions`, `brain_project`): every field, the effective status, the lateness and the age, the source's label,
# the history from its events and the documents linked to it. Keys are Brain 2's, in their order.
#
#   Task::Row.of(Task.active)   # a row per task, in the relation's order, every association loaded once
class Task::Row
  KANBAN = { "aberta" => "a fazer", "fazendo" => "fazendo", "aguardando" => "aguardando", "bloqueada" => "bloqueada", "fechada" => "feita",
    "descartada" => "descartada" }.freeze

  # How Brain 2 named whoever made an event (`by`): the owner, an agent, or the system. An Auto-sync run is an agent's
  # unattended work; the import and an extension act as the system.
  BY_OF = { "owner" => "owner", "agent" => "agent", "autosync" => "agent" }.freeze

  DROPPED = %w[ task_dropped v2_action_dropped ].freeze

  HistoryLine = Data.define(:date, :ts, :type, :by, :note)

  class << self
    def of(tasks)
      new(tasks).rows
    end
  end

  def initialize(tasks)
    @tasks = tasks.includes(:owner, :closure, :people, :blocker_links, :blocked_links, project: :goal, deliverable: :project).to_a
    # The two ends of every block, loaded once: Rails reads a through association's target one link at a time.
    preloader = ActiveRecord::Associations::Preloader
    preloader.new(records: @tasks.flat_map(&:blocker_links), associations: :blocker).call
    preloader.new(records: @tasks.flat_map(&:blocked_links), associations: :blocked).call
    @histories = Event.where(eventable_type: "Task", eventable_id: @tasks.map(&:id)).order(:id).group_by(&:eventable_id)
    @files_by_source = files_by_source
    @documents = @files_by_source.transform_values(&:first)
  end

  def rows
    @tasks.map { |task| row(task, @histories.fetch(task.id, []), @files_by_source.fetch(task.source, [])) }
  end

  private
    def row(task, history, files)
      open = task.open?
      blockers, unblocks = task.blocker_links.map(&:blocker), task.blocked_links.map(&:blocked)
      blocked = open && blockers.any?(&:open?)
      status = blocked ? "bloqueada" : task.status
      project = task.project || task.deliverable&.project
      moved_on = history.map(&:occurred_on).compact.max || task.opened_on

      { id: task.code, title: task.title, owner: task.owner.slug, owner_name: task.owner.name, list: task.list, status:,
        kanban: KANBAN.fetch(status, status), open:, mine: task.owner.owner?, due: task.due_on,
        due_in: (open && task.due_on ? (task.due_on - Current.today).to_i : nil), due_suggested: open && task.due_on.present? && task.due_suggested?,
        due_reason: task.due_reason, overdue_days: task.days_late, aging_days: (open ? (Current.today - moved_on).to_i : nil),
        effort_min: task.effort_minutes, priority: task.priority, parked: open && task.parked?, project: project&.code, project_title: project&.title,
        goal: project&.goal&.code, deliverable: task.deliverable&.code, blocked_by: blockers.select(&:open?).map(&:code),
        blocked_by_all: blockers.map(&:code), unblocks: unblocks.map(&:code), people: task.people.map(&:slug), link: task.link,
        origin: task.origin, source: task.source, source_label: Artifact.label_for(task.source, documents: @documents), prov: task.prov, opened: task.opened_on,
        closed: closed_on(task, history), how: task.closure&.how || task.drop_reason, outcome: task.closure&.outcome, history: history.map { history_line(it) },
        files: files.map(&:to_h) }
    end

    # The day it closed (Brain 2 dates a dropped task's day as `closed` too).
    def closed_on(task, history)
      if task.closed?
        task.closure&.closed_on
      elsif task.dropped?
        history.select { it.action.in?(DROPPED) }.map(&:occurred_on).compact.max
      end
    end

    # Each event as Brain 2's history line. An imported Brain 2 event keeps its own envelope (Brain2::History), so its
    # line reads as Brain 2's did; an event of Brain's own reads in the same shape from what it records.
    def history_line(event)
      if (envelope = event.particulars&.dig("v2"))
        HistoryLine.new(date: envelope["date"], ts: envelope["ts"], type: envelope["type"].to_s.split(".", 2).last, by: envelope["by"],
          note: note_of(envelope["data"] || {}))
      else
        HistoryLine.new(date: event.occurred_on&.iso8601, ts: event.created_at&.iso8601, type: event.action.to_s.delete_prefix("task_"),
          by: BY_OF.fetch(event.actor_kind, "system"), note: note_of(event.particulars || {}))
      end
    end

    # Brain 2's `_note`: what the event says in a line, or its data as `k=v` pairs. Brain's own events keep the change as
    # `before` and `after` (Eventable#state), which read as Brain 2's flat change did: the new values, a title first.
    def note_of(data)
      data["note"] || data["how"] || data["reason"] || data["title"] || after_title_of(data) || pairs_of(data["after"] || data.except("before", "after", "title"))
    end

    def after_title_of(data)
      data["after"]["title"] if data["after"].is_a?(Hash)
    end

    def pairs_of(data)
      data.map { |key, value| "#{key}=#{value}" }.join(", ")
    end

    # The documents each source names, by the source as the tasks keep it (LinkedFiles, the source's own originals).
    def files_by_source
      sources = @tasks.map(&:source).compact.uniq
      held = Original.includes(:artifact, file_attachment: :blob).where(code: sources).index_by(&:code)

      sources.to_h { |source| [ source, (held[source] ? [ LinkedFiles.file_of(held[source]) ] : []) ] }
    end
end
