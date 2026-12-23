# What the owner decided about a task (D-11, #70), read from what each event of his wrote and not from the verb it was written
# under: a merge gives a title, a link, people and blockers as their own commands do. Autonomy::OwnerWord asks an agent's act
# against these words. The date answers for itself (Task::Dueable#owner_due_changes).
module Task::Decidable
  extend ActiveSupport::Concern

  # Every event that writes a task's fields: how its words are read, or why it holds none. A new one without an answer fails
  # test/models/task/decidable_test.rb. What he does by accepting a proposal, in a batch, by an undo or a redo, or through an
  # extension's command is written by these same events, in his voice.
  DECIDES = {
    "task_updated" => :own_words, "task_involved" => :own_words, "task_uninvolved" => :own_words, "task_blocked" => :own_words,
    "task_unblocked" => :own_words, "task_noted" => :own_words, "task_note_removed" => :own_words,
    "task_merged" => :merge_words, "task_unmerged" => :unmerge_words, "v2_action_updated" => :brain2_words,
    "task_opened" => "what a task is opened with is no decision on each of its fields (ADR-0003)",
    "v2_action_opened" => "as task_opened",
    "task_closed" => "Task::Closeable#kept_open_by_owner? reads it", "v2_action_closed" => "as task_closed",
    "task_dropped" => "Task::Closeable#kept_open_by_owner? reads it", "v2_action_dropped" => "as task_dropped",
    "task_reopened" => "Task::Closeable#kept_open_by_owner? reads it", "v2_action_reopened" => "as task_reopened",
    "task_due_set" => "Task::Dueable#owner_due_changes reads it", "task_due_suggested" => "as task_due_set",
    "task_due_cleared" => "as task_due_set", "task_due_restored" => "as task_due_set", "task_due_confirmed" => "as task_due_set",
    "task_parked" => "parking is an owner act, both ways", "task_unparked" => "as task_parked",
    "task_not_duplicate" => "Task::PairRuling reads it", "task_not_duplicate_retracted" => "as task_not_duplicate",
    "person_merged" => "it says two people are one, and a word on either is read as one on who stays (`standing`)",
    "person_unmerged" => "as person_merged"
  }.freeze

  BRAIN2_FIELDS = { "title" => "title", "list" => "list", "status" => "status", "priority" => "priority", "link" => "link",
    "owner" => "owner", "project" => "project", "deliverable" => "deliverable", "effort_min" => "effort" }.freeze

  def owner_words
    (owner_events + merges_elsewhere.select(&:by_owner?)).sort_by(&:id).reverse.flat_map { |event| words_of(event) }
  end

  # The merge an unmerging took back: the last of the same duplicate before it, on the task that stayed.
  def self.merge_undone_by(event)
    Event.where(eventable_type: "Task", eventable_id: event.eventable_id, action: "task_merged", id: ...event.id).order(id: :desc)
      .find { it.particulars["from"] == event.particulars["from"] }
  end

  private
    def words_of(event)
      reader = DECIDES[event.action]
      return [] unless reader.is_a?(Symbol)

      send(reader, event).map { |verb, particulars| Autonomy::OwnerWord::Word.new(event:, verb: verb.to_s, particulars:) }
    end

    def own_words(event)
      said = event.particulars
      said = said.merge("person" => standing(said["person"])) if said.key?("person")
      sides = said.slice("before", "after").transform_values { it.key?("owner") ? it.merge("owner" => standing(it["owner"])) : it }

      [ [ event.action.delete_prefix("task_"), said.merge(sides) ] ]
    end

    # On the task that stays, all of it; on one whose blocker moved, the block alone.
    def merge_words(event)
      merging = event.particulars
      people, note = event.eventable_id == id ? [ Array(merging["people"]), merging["note"].presence ] : [ [], nil ]

      [ *(edit_words(*merging.values_at("before", "after"), Task::Duplicable::MERGED_FIELDS) if event.eventable_id == id),
        *people.map { [ :involved, { "person" => standing(it) } ] }, *([ [ :noted, { "note" => note } ] ] if note),
        *block_words(:blocked, merging["links_added"]), *block_words(:unblocked, merging["links_removed"]) ]
    end

    # The merge's words the other way round; of the fields, those that went back.
    def unmerge_words(event)
      merging = Task::Decidable.merge_undone_by(event)&.particulars or return []
      return block_words(:unblocked, merging["links_added"]) + block_words(:blocked, merging["links_removed"]) unless event.eventable_id == id

      [ *edit_words(*merging.values_at("after", "before"), Task::Duplicable::MERGED_FIELDS & Array(event.particulars["restored"])),
        *Array(merging["people"]).map { [ :uninvolved, { "person" => standing(it) } ] },
        *block_words(:unblocked, merging["links_added"]), *block_words(:blocked, merging["links_removed"]) ]
    end

    # A Brain 2 edit keeps only what it gave, so what stood before is read from the task's earlier ones.
    def brain2_words(event)
      given = brain2_state(event)
      before = events.where(action: %w[ v2_action_opened v2_action_updated ], id: ...event.id).order(:id).map { brain2_state(it) }.reduce({}, :merge)
      blockers = given.key?("blocked_by") ? [ before["blocked_by"].to_a, given["blocked_by"] ] : [ [], [] ]

      [ *edit_words(before, given, BRAIN2_FIELDS.values & given.keys),
        *Array(event.particulars.dig("v2", "data", "people_add")).map { [ :involved, { "person" => standing(it) } ] },
        *(blockers.last - blockers.first).map { [ :blocked, { "blocked_by" => it } ] },
        *(blockers.first - blockers.last).map { [ :unblocked, { "blocked_by" => it } ] } ]
    end

    def brain2_state(event)
      data = event.particulars.dig("v2", "data").to_h
      state = BRAIN2_FIELDS.filter_map { |theirs, ours| [ ours, Brain2::Fold.code(data[theirs]) ] if data[theirs].present? }.to_h
      state["owner"] = standing(state["owner"]) if state.key?("owner")
      cleared = BRAIN2_FIELDS.slice(*Array(data["clear"])).values

      { **state, **cleared.index_with(nil), **(data.key?("blocked_by") ? { "blocked_by" => Array(data["blocked_by"]).map { Brain2::Fold.code(it) } } : {}) }
    end

    def edit_words(before, after, fields)
      changed = fields.reject { before[it] == after[it] }
      changed.any? ? [ [ :updated, { "before" => before.slice(*changed), "after" => after.slice(*changed) } ] ] : []
    end

    def block_words(verb, links)
      Array(links).filter_map { |blocker, blocked| [ verb, { "blocked_by" => blocker } ] if blocked == code }
    end

    # The merges of two other tasks that moved a blocker of this one, and their undoing: recorded on the task that stayed.
    def merges_elsewhere
      merges = Event.where(eventable_type: "Task", action: "task_merged").where.not(eventable_id: id).where("particulars LIKE ?", "%\"#{code}\"%").to_a
      undone = Event.where(eventable_type: "Task", action: "task_unmerged", eventable_id: merges.map(&:eventable_id))
      merges + undone.select { Task::Decidable.merge_undone_by(it).in?(merges) }
    end

    def standing(slug)
      Person.find_by(slug:)&.survivor&.slug || slug
    end
end
