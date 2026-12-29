# What became of a merge's duplicate after the merge, or after its undo. A merge is recorded on the task that stayed, and its Desfazer
# needs the duplicate as the merge left it: dropped, as a duplicate of that task. The undo's own Desfazer, which merges again, needs it
# as the undo left it, with nothing done to it since. Where he reopened it, closed it, changed it or merged it into a third task, that has
# to be taken back first: Desfazer is not offered (`held_up`), and one asked for all the same is refused with those changes named, the
# newest first (`changes`).
class Task::PairSince
  class << self
    # With `ignoring`, the events undone together with these and before them, a pair they put back as it was is not held up.
    def held_up(events, ignoring: [])
      merged, unmerged = events.select { it.action.in?(Task::MergeParts::PAIR) }.partition { it.action.task_merged? }

      apart(merged, ignoring) + changed(unmerged, ignoring)
    end

    # Every change of the duplicate that has to go, from the one that took it out of the pair on. One made by another merge is that merge.
    def changes(event)
      part = parts([ event ])[event.id]
      return [] unless part

      # An older Brain let him undo the part on its own.
      standing = Event.standing_after([ part ]).fetch(part.id) | Event.standing(part.undone_by.ids)
      later = Event.where(id: standing).order(:id).to_a
      later = later.drop(later.rindex { reopened?(it, event) } || later.size) if event.action.task_merged?
      wholes = Event.undone_through(later)

      later.map { wholes.fetch(it.id, it) }.uniq.reverse
    end

    # What the merge an undo took back was told, for its redo: the title he gave the task that stays, and the reason of the drop.
    def said_in(unmerged)
      title = unmerged.undoes_event.particulars.dig("after", "title") if unmerged.undoes_event && Array(unmerged.particulars["restored"]).include?("title")

      { title:, reason: parts([ unmerged ])[unmerged.id]&.particulars&.dig("before", "reason") }.compact
    end

    private
      # The merges whose duplicate is no duplicate of that task by now.
      def apart(merged, ignoring)
        return [] if merged.none?

        ends = Task.where(code: merged.map { it.particulars["from"] }, status: "descartada").pluck(:code, :duplicate_of_id).to_h
        gone = merged.reject { ends[it.particulars["from"]] == it.eventable_id }
        ignoring.any? ? gone.reject { |event| changes(event).then { it.any? && (it.map(&:id) - ignoring).empty? } } : gone
      end

      def changed(unmerged, ignoring)
        parts = parts(unmerged)
        since = Event.standing_after(parts.values, ignoring:)
        unmerged.select { parts[it.id] && since[parts[it.id].id].any? }
      end

      # The event each of these made on the duplicate as it was recorded: the drop, or the reopening ({ id => event }).
      def parts(pairs)
        return {} if pairs.none?

        made = Event.where(eventable_type: "Task", action: Task::MergeParts::OWN, id: pairs.map(&:id).min..)
          .where(eventable_id: Task.where(code: pairs.map { it.particulars["from"] }).select(:id)).order(:id).to_a
        wholes = Event.undone_through(made)
        pairs.to_h { |pair| [ pair.id, made.find { wholes[it.id] == pair && it.undoes_event_id == pair.undoes_event_id } ] }.compact
      end

      def reopened?(change, merged)
        change.action.task_reopened? && change.particulars.dig("before", "duplicate_of") == merged.code
      end
  end
end
