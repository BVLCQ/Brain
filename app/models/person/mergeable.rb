# Two records of one person (Brain 2's `person merge <id> --into <keep>` and its fold, state._merge_person): the
# duplicate merges into the person who stays. The duplicate's names become the survivor's aliases, its role, relation
# and e-mail fill the survivor's blanks, and everything that pointed at it moves to the survivor: the tasks it owns,
# the tasks it is involved in, the decisions it made, the documents that cite it and the projects it leads. The
# duplicate's row stays, `merged_into` the survivor, so its slug still resolves and its page opens the survivor's.
#
# Merging is the owner's act, in person or relayed with his words (spec/02 §4, ADR-0003 class 3): an agent alone and
# nobody present are refused. It is undoable: `person_merged` is recorded on the survivor with exactly what moved, and
# `unmerge` puts back what still points where the merge left it. A later change of the survivor supersedes the merge
# (the stack rule), and so does the survivor's own merge into someone else, so an undo never writes over a newer edit.
# A seat removed and re-added on the survivor after a merge goes back to the duplicate on undo: task edits record on
# the task, not on the person.
#
# The owner is never the duplicate: his tasks are `mine`, which only he may own (D-10). A duplicate of the owner merges
# into him, and then his profile's fields (C-10) are not filled. An extension's own references to a person
# (`processes.owner_slug`, an opportunity's people) are the extension's to keep: the Core never writes them (N-02), and
# they reach the survivor through the merged row, which resolves to it.
module Person::Mergeable
  extend ActiveSupport::Concern

  FILLED_FIELDS = %w[ role relation email ].freeze
  # The rows that name a person, by table: the record they belong to, which a person sits on once.
  JOINS = { "involvements" => [ Involvement, :task_id ], "deciders" => [ Decider, :decision_id ], "artifact_people" => [ ArtifactPerson, :artifact_id ] }.freeze

  included do
    acts :merged, as: :owner_act, undo: ->(event, **provenance) { unmerge(event.particulars["from"], reason: event.undo_reason, **provenance) }
    acts :unmerged, as: :owner_act, undo: ->(event, **provenance) {
      refuse_merged_since(:merged) if merged_into
      Person.find_by!(slug: event.particulars["from"]).merge(into: self, **provenance)
    }

    has_many :absorbed, class_name: "Person", foreign_key: :merged_into_id, inverse_of: :merged_into, dependent: :restrict_with_exception
  end

  # This person is the duplicate; `into` (any name the resolver takes) stays. Returns the survivor.
  def merge(into:, reason: nil, prov: nil, source: nil, occurred_on: nil)
    transaction do
      plan = merge_plan(into, reason:)
      survivor = Person.find_by!(slug: plan.into[:slug])
      moved = move_everything_to(survivor, plan)
      update!(merged_into: survivor)
      survivor.track_event :merged, prov:, source:, occurred_on:, particulars: { from: slug, into: survivor.slug, reason: plan.why, **moved }.compact
      Search::NamesJob.perform_later(id, survivor.id)
      survivor
    end
  end

  # What merging into `into` would write, written nowhere (Person::Merge), or the refusal, before anyone is asked: first of
  # who may not.
  def merge_plan(into, reason: nil)
    self.class.require_owner_gate(:merged, :merge_owner_only)
    survivor = self.class.resolve(into)
    refuse_merge(survivor)

    Person::Merge.plan(self, survivor, why: reason.presence)
  end

  # On the survivor: takes the merge of `from` back. What moved comes back while it still points at the survivor; what
  # has moved again since stays where it went.
  #
  # A survivor merged away since (Y into X, then X into S) holds nothing of the first merge any more: X's references,
  # aliases and fields went on to S, with no event on X for the stack rule to see. Its undo is refused until X's own
  # merge is undone, the later change first, as the stack rule asks of any other.
  def unmerge(from, reason: nil, prov: nil, source: nil, occurred_on: nil)
    duplicate = self.class.find_by(slug: from.to_s)
    merging = duplicate && duplicate.merged_into_id == id && events.where(action: "person_merged").order(id: :desc).find { it.particulars["from"] == duplicate.slug }
    refuse_to(:unmerged, :not_merged, from: from.to_s) unless merging
    refuse_merged_since(:unmerged) if merged_into
    self.class.require_owner_gate(:unmerged, :merge_owner_only)

    transaction do
      restored = move_back(duplicate, merging.particulars)
      duplicate.update!(merged_into: nil)
      track_event :unmerged, prov:, source:, occurred_on:, particulars: { from: duplicate.slug, into: slug, reason: reason.presence, restored: }.compact
      Search::NamesJob.perform_later(id, duplicate.id)
      duplicate
    end
  end

  private
    # His merge gives the one who stays the fields it filled and the names it brought, as an edit would (D-11).
    def words_of(event)
      return super unless event.action == "person_merged"

      filled = event.particulars["filled"].to_h
      [ [ :revised, { "before" => { **filled.transform_values { nil }, "aliases" => [] }, "after" => { **filled, "aliases" => event.particulars["names"].to_a } } ] ]
    end

    # What Brain 2's merges into this person filled, worked out from the ledger (D-11, #70): Brain 2 keeps the merge on
    # the one who went alone, and his word must be read on the survivor. The names it brought and the fields it filled,
    # in the words of this record's own revision (Person::Mergeable#words_of).
    def carried_owner_words
      merged_people.filter_map do |person, event|
        old = Autonomy::Brain2Words.new(person).final_state
        mine = Autonomy::Brain2Words.new(self).state_before(event)
        names = [ person.slug, old["name"], old["email"].presence, *old["aliases"] ].compact_blank.uniq
          .reject { |name| names_of(mine).any? { Folding.fold(it) == Folding.fold(name) } }
        filled = %w[ role relation email ].index_with { |field| old[field].presence if mine[field].blank? }.compact
        next if names.none? && filled.none?

        Autonomy::OwnerWord::Word.new(event:, verb: "revised",
          particulars: { "before" => { **filled.transform_values { nil }, "aliases" => [] }, "after" => { **filled, "aliases" => names } })
      end
    end

    def refuse_merge(survivor)
      refuse_to(:merged, :merge_owner) if owner?
      refuse_to(:merged, :already_merged, into: merged_into.slug) if merged_into
      refuse_to(:merged, :merge_self) if survivor == self
    end

    # The stack rule's own refusal, so every face words it as one: the owner's toast says to undo what came after first.
    # It stops the undo of a merge into this person, and the redo of one taken back, once this person merged away since.
    def refuse_merged_since(act)
      message = I18n.t(:merged_since, scope: self.class.refusal_scope, action: "person_#{act}", person: slug, into: merged_into.slug)
      raise Event::Undoable::Refused.new(:superseded, message)
    end

    # Writes the plan, and answers what the event keeps of it.
    #
    # A row of the duplicate moves to the survivor, unless the survivor already sits on that record: then the row goes, and
    # the record is kept, so unmerge can sit the duplicate there again. Both are kept as records, never as row ids: a later
    # merge can drop the moved row and its undo seat the survivor again on a new row (Y into X, X into S, then both undone
    # in order), and the older undo must still find X's seat on that record.
    def move_everything_to(survivor, plan)
      aliases.where(id: plan.aliases_moved.keys).each { it.update!(person: survivor) }
      added = plan.aliases_added.map { survivor.aliases.create!(name: it).id }
      aliases.reset
      survivor.aliases.reset
      survivor.update!(plan.filled) if plan.filled.any?
      Task.where(id: plan.tasks.keys).update_all(owner_id: survivor.id)
      Project.where(id: plan.projects.keys).update_all(owner_id: survivor.id)

      JOINS.each do |table, (model, record)|
        rows = model.where(person_id: id)
        rows.where(record => Array(plan.joins[table]["dropped"])).delete_all
        rows.where(record => Array(plan.joins[table]["moved"])).update_all(person_id: survivor.id)
      end
      Decision.where(id: Array(plan.joins["deciders"]&.dig("dropped"))).touch_all # it lost a decider, whose name its search text had
      { **plan.particulars, aliases_added: added, names: plan.aliases_moved.values + plan.aliases_added }.compact_blank
    end

    def move_back(duplicate, moved)
      aliases.where(id: moved["aliases_added"]).destroy_all
      aliases.where(id: moved["aliases_moved"]).each { it.update!(person: duplicate) }
      unfill(moved["filled"].to_h)
      tasks = Task.where(id: moved["tasks"], owner_id: id).update_all(owner_id: duplicate.id)
      projects = Project.where(id: moved["projects"], owner_id: id).update_all(owner_id: duplicate.id)
      joins = JOINS.to_h { |table, (model, record)| [ table, move_rows_back(model, record, duplicate, moved[table].to_h) ] }
      aliases.reset

      { tasks:, projects:, **joins }.compact_blank
    end

    # A field the merge filled is blank again while it still holds what the merge wrote.
    def unfill(filled)
      kept = filled.select { |field, value| self[field] == value }
      update!(kept.transform_values { nil }) if kept.any?
    end

    def move_rows_back(model, record, duplicate, moved)
      back = model.where(person_id: id, record => Array(moved["moved"])).update_all(person_id: duplicate.id)
      again = Array(moved["dropped"]).reject { model.exists?(person_id: duplicate.id, record => it) }
      again.each { model.create!(person: duplicate, record => it) }
      back + again.size
    end

    # The people Brain 2 merged into this one, with the ledger event of each merge: recorded on the one who went.
    def merged_people
      Person.where(merged_into_id: id).filter_map do |person|
        event = person.events.find_by(action: "v2_person_merged")
        next unless event&.particulars&.dig("v2", "data", "into") == slug

        [ person, event ]
      end
    end

    # Every name he answered as, the ledger's own (Brain2::Fold#names_of).
    def names_of(state) = [ state["name"], slug, state["email"].presence, *Array(state["aliases"]) ].compact_blank
end
