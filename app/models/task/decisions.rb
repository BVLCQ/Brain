# What the owner decided about a task (D-11, #70), read from what each event of his wrote and not from the verb it was written
# under: a merge gives a title, a link, people and blockers as their own commands do. Autonomy::OwnerWord asks an agent's act
# against these words. The date answers for itself (Task::Dueable#owner_due_changes).
#
# His word goes with the value: what he had set on a duplicate is his on the task that stays, whoever merged them, through any
# number of merges, until the merge is undone.
class Task::Decisions
  # Every event that writes a task's fields: how its words are read, or why it holds none. A new one without an answer fails
  # test/models/task/decisions_test.rb. What he does by accepting a proposal, in a batch, by an undo or a redo, or through an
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

  # `before` is the id of the event to stop at: what he had said by then.
  def initialize(task, before: nil)
    @task, @before = task, before
  end

  # The newest first.
  def words
    timeline.reverse.flat_map { |event| words_of(event) + carried_by(event) }
  end

  private
    def timeline
      own = @task.events.where(id: ...@before).select { it.by_owner? || it.action == "task_merged" }
      (own + merges_elsewhere + brain2_elsewhere).sort_by(&:id)
    end

    def words_of(event)
      reader = DECIDES[event.action]
      return [] unless event.by_owner? && reader.is_a?(Symbol)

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
      links = block_words(:blocked, merging["links_added"]) + block_words(:unblocked, merging["links_removed"])
      return links unless here?(event)

      note = merging["note"].presence
      [ *edit_words(*merging.values_at("before", "after"), Task::Duplicable::MERGED_FIELDS),
        *Array(merging["people"]).map { [ :involved, { "person" => standing(it) } ] }, *([ [ :noted, { "note" => note } ] ] if note), *links ]
    end

    # The merge's words the other way round; of the fields, those that went back.
    def unmerge_words(event)
      merging = merges.undone_by(event)&.particulars or return []
      links = block_words(:unblocked, merging["links_added"]) + block_words(:blocked, merging["links_removed"])
      return links unless here?(event)

      [ *edit_words(*merging.values_at("after", "before"), Task::Duplicable::MERGED_FIELDS & Array(event.particulars["restored"])),
        *Array(merging["people"]).map { [ :uninvolved, { "person" => standing(it) } ] }, *links ]
    end

    # A Brain 2 edit keeps only what it gave, so both sides are the importer's own state of the task, before it and after.
    def brain2_words(event)
      before, after = event.eventable.brain2_states.fetch(event.id)
      return [] if before.empty?
      return brain2_blocks(event, before, after) unless here?(event)

      sides = [ before, after ].map { |side| BRAIN2_FIELDS.to_h { |theirs, ours| [ ours, side[theirs].presence ] } }
      sides.each { it["owner"] = standing(it["owner"]) }

      note = event.particulars.dig("v2", "data", "note").presence
      [ *edit_words(*sides, BRAIN2_FIELDS.values), *([ [ :noted, { "note" => note.to_s } ] ] if note), *(after["people"] - before["people"]).map { [ :involved, { "person" => standing(it) } ] },
        *(after["blocked_by"] - before["blocked_by"]).map { [ :blocked, { "blocked_by" => it } ] },
        *(before["blocked_by"] - after["blocked_by"]).map { [ :unblocked, { "blocked_by" => it } ] } ]
    end

    # Brain 2 could also say a block from the side of the task that blocks (`unblocks`).
    def brain2_blocks(event, before, after)
      blocker, sides = event.eventable.code, [ before, after ].map { it["unblocks"].include?(@task.code) }

      case sides
      when [ false, true ] then [ [ :blocked, { "blocked_by" => blocker } ] ]
      when [ true, false ] then [ [ :unblocked, { "blocked_by" => blocker } ] ]
      else []
      end
    end

    def brain2_elsewhere
      return [] if @task.brain2_states.empty?

      Event.where(eventable_type: "Task", action: "v2_action_updated").where.not(eventable_id: @task.id).where("particulars LIKE '%\"unblocks\"%'")
        .includes(:eventable).select(&:by_owner?)
    end

    # What a merge that stands brought along of what he had said, however it was merged. (A block he had put on another task is
    # not: a merge that would move it is proposed, Task::PairRuling.)
    def carried_by(event)
      return [] unless event.action == "task_merged" && here?(event) && merges.standing?(event)

      duplicate = Task.find_by(code: event.particulars["from"])
      duplicate ? said_of_the_duplicate(self.class.new(duplicate, before: event.id).words, link: event.particulars.dig("after", "link")) : []
    end

    # The task that stays holds every person and blocker of the duplicate, whether the merge had to move them or it had them
    # already; the duplicate's owner joins its people; and the link is the duplicate's when it is the one that was left.
    def said_of_the_duplicate(words, link:)
      edits = words.select { it.verb == "updated" }
      owner = edits.find { it.particulars["after"].key?("owner") }
      links = edits.select { it.particulars["after"].key?("link") }
      links = [] unless link.present? && links.first&.particulars&.dig("after", "link") == link

      [ *given(words, "involved", "uninvolved", "person"), *given(words, "blocked", "unblocked", "blocked_by"),
        *(owner.with(verb: "involved", particulars: { "person" => owner.particulars["after"]["owner"] }) if owner),
        *links.map { |word| word.with(particulars: word.particulars.slice("before", "after").transform_values { it.slice("link") }) } ]
    end

    # Of a pair of verbs, his last word on each person or blocker, where it was to give it.
    def given(words, verb, opposite, about)
      words.select { it.verb.in?([ verb, opposite ]) }.uniq { it.particulars[about] }.select { it.verb == verb }
    end

    def edit_words(before, after, fields)
      changed = fields.reject { before[it] == after[it] }
      changed.any? ? [ [ :updated, { "before" => before.slice(*changed), "after" => after.slice(*changed) } ] ] : []
    end

    def block_words(verb, links)
      Array(links).filter_map { |blocker, blocked| [ verb, { "blocked_by" => blocker } ] if blocked == @task.code }
    end

    def here?(event) = event.eventable_id == @task.id

    # The merges of two other tasks that moved a blocker of this one, and their undoing: recorded on the task that stayed.
    def merges_elsewhere = merges.events.select { !here?(it) && merges.named?(it, @task.code) }

    def merges
      @merges ||= Task::MergeHistory.of(@task, before: @before)
    end

    def standing(slug)
      @survivors ||= Person.where.not(merged_into_id: nil).to_h { [ it.slug, it.survivor.slug ] }
      @survivors.fetch(slug, slug)
    end
end
