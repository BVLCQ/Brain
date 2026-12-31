# What belongs to a merge, on the task that went: the drop the merge made there, and the reopening its undo made. Each has the
# event of the pair on the task that stayed (`whole`): that one's Desfazer takes both back, and alone either would leave the pair
# half undone.
#
# A merge is recorded right before its drop, and its undo right before its reopening, so a part is told by its place and the older
# events answer the same. Whatever he did on the task later is his own. A drop that undoes a reopening says again the drop that
# reopening took back (`first_said`), and belongs where that one does. It is found by the event undone: he may have dropped the task
# again in between, so the last drop before it can be another.
class Task::MergeParts
  PAIR = %w[ task_merged task_unmerged ].freeze
  OWN = %w[ task_dropped task_reopened ].freeze

  # Of the tasks these events are on, in one read however many they are.
  def self.of(events)
    codes = events.to_h { [ it.eventable_id, it.code ] }
    # Only tasks have the pair's acts; saying so again here would have SQLite look through the events of every task.
    history = Event.where(eventable_type: "Task", action: OWN, eventable_id: codes.keys)
      .or(Event.where(action: PAIR).where("json_extract(particulars, '$.from') IN (?)", codes.values)).order(:id)

    new history.group_by { PAIR.include?(it.action) ? it.particulars["from"] : codes.fetch(it.eventable_id) }.values
  end

  def initialize(histories)
    @wholes, @first_said = {}, {}
    histories.each { read(it) }
  end

  def whole(event) = @wholes[event.id]

  def first_said(drop) = @first_said.fetch(drop.id)

  private
    def read(history)
      said, took_back = nil, {}

      [ nil, *history ].each_cons(2) do |before, event|
        case event.action
        when "task_dropped"
          @wholes[event.id] = before if before&.action == "task_merged"
          said = took_back[event.undoes_event_id] || event
          @first_said[event.id] = said
          @wholes[event.id] ||= @wholes[said.id]
        when "task_reopened"
          @wholes[event.id] = before if before&.action == "task_unmerged"
          took_back[event.id] = said
        end
      end
    end
end
