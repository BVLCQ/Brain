# The merges that touched a task and their undoing, read at once: those recorded on it, and those recorded on another task that
# name it (a merge moved its blocker). Each undoing takes back the last merge of the same duplicate before it.
class Task::MergeHistory
  attr_reader :events

  def self.of(task, before: nil)
    naming = Event.where(eventable_type: "Task", action: "task_merged", id: ...before).where("particulars LIKE ?", "%\"#{task.code}\"%")
    stayed = naming.pluck(:eventable_id) | [ task.id ]
    new Event.where(eventable_type: "Task", eventable_id: stayed, action: %w[ task_merged task_unmerged ], id: ...before).order(:id).to_a
  end

  def initialize(events)
    @events, @undone = events, {}

    events.group_by { [ it.eventable_id, it.particulars["from"] ] }.each_value do |pair|
      pair.each_cons(2) { |merged, unmerged| @undone[unmerged.id] = merged if unmerged.action == "task_unmerged" }
    end
  end

  def undone_by(unmerged) = @undone[unmerged.id]

  def standing?(merged)
    @undone.values.none? { it.id == merged.id }
  end

  # Whether the merge, or the one this undoing took back, moved a block of the task with this code.
  def named?(event, code)
    merging = (undone_by(event) || event).particulars
    [ *merging["links_added"], *merging["links_removed"] ].any? { |_, blocked| blocked == code }
  end
end
