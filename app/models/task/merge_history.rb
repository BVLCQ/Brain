# The merges that touched a task and their undoing, read at once: those recorded on it, and those recorded on another task that
# name it (a merge moved its blocker). Each undoing takes back the last merge of the same duplicate that still stood, as an undo only
# goes on the newest one: a pair merged, reopened and merged again is taken apart the second merge first.
class Task::MergeHistory
  attr_reader :events

  # What was merged and taken apart between these two, on the one that stayed.
  def self.between(duplicate, keep)
    new keep.events.where(action: Task::MergeParts::PAIR).order(:id).select { it.particulars["from"] == duplicate.code }
  end

  def self.of(task, before: nil)
    naming = Event.where(eventable_type: "Task", action: "task_merged", id: ...before).where("particulars LIKE ?", "%\"#{task.code}\"%")
    stayed = naming.pluck(:eventable_id) | [ task.id ]
    new Event.where(eventable_type: "Task", eventable_id: stayed, action: Task::MergeParts::PAIR, id: ...before).order(:id).to_a
  end

  def initialize(events)
    @events, @undone = events, {}

    events.group_by { [ it.eventable_id, it.particulars["from"] ] }.each_value do |pair|
      pair.each_with_object([]) do |event, standing|
        event.action.task_merged? ? standing.push(event) : @undone[event.id] = standing.pop
      end
    end
  end

  def undone_by(unmerged) = @undone[unmerged.id]

  def standing?(merged)
    @undone.values.compact.none? { it.id == merged.id }
  end

  # The merge that holds the pair together, or nil.
  def last_standing = events.select { it.action.task_merged? && standing?(it) }.last

  # Whether the merge, or the one this undoing took back, moved a block of the task with this code.
  def named?(event, code)
    merging = (undone_by(event) || event).particulars
    [ *merging["links_added"], *merging["links_removed"] ].any? { |_, blocked| blocked == code }
  end
end
