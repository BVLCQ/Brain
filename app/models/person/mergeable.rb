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
    self.class.require_owner_gate(:merged, :merge_owner_only)
    survivor = self.class.resolve(into)
    refuse_merge(survivor)

    survivor.transaction do
      moved = move_everything_to(survivor)
      update!(merged_into: survivor)
      survivor.track_event :merged, prov:, source:, occurred_on:, particulars: { from: slug, into: survivor.slug, reason: reason.presence, **moved }.compact
      survivor
    end
  end

  # What a merge into `survivor` would move, counted for the owner's dialog before he confirms.
  def merge_preview(survivor)
    survivor = self.class.resolve(survivor)

    { tasks: Task.where(owner_id: id).count, involvements: Involvement.where(person_id: id).count, decisions: Decider.where(person_id: id).count,
      documents: ArtifactPerson.where(person_id: id).count, projects: Project.where(owner_id: id).count,
      aliases: names.reject { |name| name.length > Person::NAME_LIMIT || name == filling_email(survivor) || survivor.names.any? { Folding.fold(it) == Folding.fold(name) } }
        .uniq { Folding.fold(it) } }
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
      duplicate
    end
  end

  private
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

    def move_everything_to(survivor)
      aliases_moved, aliases_added = move_aliases_to(survivor)
      filled = fill_blanks_of(survivor)
      tasks = Task.where(owner_id: id).order(:id).ids
      Task.where(id: tasks).update_all(owner_id: survivor.id)
      projects = Project.where(owner_id: id).order(:id).ids
      Project.where(id: projects).update_all(owner_id: survivor.id)
      joins = JOINS.to_h { |table, (model, record)| [ table, move_rows(model, record, survivor) ] }

      { aliases_moved:, aliases_added:, filled:, tasks:, projects:, **joins }.compact_blank
    end

    # The duplicate's aliases move to the survivor, but one the survivor already answers to, which stays behind with the
    # merged row; then its name, slug and e-mail become aliases of the survivor, unless the survivor answers to them or
    # they are longer than an alias may be (an e-mail can be): the merged row, which resolves to the survivor, keeps those.
    # An e-mail that fills the survivor's blank e-mail is not an alias too: Apelidos would drop it as the person's own.
    def move_aliases_to(survivor)
      known = survivor.names.map { Folding.fold(it) }.to_set
      moving = aliases.reject { known.include?(it.folded_name) }
      moving.each { it.update!(person: survivor) }
      known.merge(moving.map(&:folded_name))

      added = [ name, slug, (email unless filling_email(survivor)) ].compact_blank.uniq { Folding.fold(it) }
        .reject { known.include?(Folding.fold(it)) || it.length > Person::NAME_LIMIT }
        .map { survivor.aliases.create!(name: it).id }
      aliases.reset
      survivor.aliases.reset
      [ moving.map(&:id), added ]
    end

    # The duplicate's e-mail, when the merge writes it into the survivor's blank one.
    def filling_email(survivor)
      email.presence unless survivor.owner? || survivor.email.present?
    end

    def fill_blanks_of(survivor)
      return {} if survivor.owner?

      FILLED_FIELDS.to_h { [ it, self[it] ] }.select { |field, value| value.present? && survivor[field].blank? }.tap do |filled|
        survivor.update!(filled) if filled.any?
      end
    end

    # A row of the duplicate moves to the survivor, unless the survivor already sits on that record: then the row goes,
    # and the record is kept, so unmerge can sit the duplicate there again. Both are kept as records, never as row ids:
    # a later merge can drop the moved row and its undo seat the survivor again on a new row (Y into X, X into S, then
    # both undone in order), and the older undo must still find X's seat on that record.
    def move_rows(model, record, survivor)
      rows = model.where(person_id: id).order(:id).to_a
      taken = model.where(person_id: survivor.id, record => rows.map { it[record] }).pluck(record).to_set
      dropped, moving = rows.partition { taken.include?(it[record]) }

      model.where(id: dropped.map(&:id)).delete_all
      model.where(id: moving.map(&:id)).update_all(person_id: survivor.id)
      { "moved" => moving.map { it[record] }, "dropped" => dropped.map { it[record] } }.compact_blank.presence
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
end
