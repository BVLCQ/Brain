# What got delivered (`WIN-0146`, Brain 2's `delivery`): its result, the evidence, and the impact, the way it moves
# the organisation's needle. Recording one is a fact, so an agent names its source (C-05). Rich auto-close (D-02)
# records one or revises it.
#
# The ref is polymorphic: a task, a deliverable or a project, given as a record or as any form of its code.
class Win < ApplicationRecord
  include Codeable, Eventable, Memorable, Refusable

  self.code_prefix = "WIN"

  # The code sequence a ref is numbered in → its model. A deliverable is numbered in its project's (`PROJ-3`).
  REF_TYPES = { "TASK" => "Task", "PROJ" => "Project", Codes::DELIVERABLE_SEQUENCE => "Deliverable" }.freeze
  EDITABLE = %i[ title ref result evidence impact ].freeze

  facts :recorded
  # Taking a win back removes it (P4-09: undoing a rich close takes back the win it recorded), so it is the owner's, as
  # every delete is (D-04); recording it again keeps its code.
  acts :recorded, as: :fact, undo: ->(_event, **provenance) { withdraw(**provenance) }
  acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { revise(**event.particulars["before"].symbolize_keys, **provenance) }
  acts :withdrawn, as: :owner_act, brings_back: true, undo: ->(event, **provenance) { Win.restore(event, **provenance) }

  brain2_words({ v2_delivery_recorded: "what a win was recorded with is no decision on each field (ADR-0003); Brain 2 takes none out" })

  belongs_to :ref, polymorphic: true, optional: true

  # A title he ended counts as in use only where it is still recorded: a win's place is its ref (D-11, #70). One he took
  # out of a project is not kept from another by a win of the same name there.
  def title_siblings
    ref ? self.class.where(ref_type:, ref_id:) : self.class.where(ref_type: nil, ref_id: nil)
  end

  ends_titles(ends: %w[ win_withdrawn ], backs: %w[ win_recorded ]) { none }

  # A win that was taken out, as its event keeps it. One that went only because he took back the close that recorded it was
  # about the close, not the win (Task::Closeable#kept_open_by_owner?).
  Withdrawn = Data.define(:event) do
    delegate :code, to: :event

    def id = event.eventable_id
    def title = event.particulars.dig("before", "title")
    def ended_by_owner(_ending) = (event if event.by_owner? && !went_with_its_close?)

    # Where it was recorded: its ref, the place its title was his in (D-11, #70). A ref Brain no longer holds says
    # no place (nil), so its title is read nowhere.
    def ref_place
      code = event.particulars.dig("before", "ref").presence
      return [ nil, nil ] unless code

      record = Win.ref_for(:title_word, code)
      [ record.class.polymorphic_name, record.id ]
    rescue Brain::Error
      nil
    end

    def went_with_its_close?
      Event.where(action: "task_closed").where("json_extract(particulars, '$.win_event_id') = ?", event.undoes_event_id).any?(&:undone?)
    end
  end

  include Searchable

  validates :title, :delivered_on, presence: true
  validates :ref_type, inclusion: { in: REF_TYPES.values }, allow_nil: true

  class << self
    # Brain 2's `delivery <title> --ref --result --evidence --impact`.
    def record(title:, ref: nil, result: nil, evidence: nil, impact: nil, prov: nil, source: nil, occurred_on: nil)
      transaction do
        win = create!(title:, ref: ref_for(:recorded, ref), result:, evidence:, impact:, delivered_on: occurred_on || Current.today)
        event = win.track_event :recorded, prov:, source:, occurred_on:, particulars: { after: win.state.compact }
        win.tap { it.update!(prov: event.prov, source: event.source) }
      end
    end

    # The inverse of a withdrawal: the same win again, as the withdrawal recorded it. Its own row (ids are never reused,
    # AUTOINCREMENT), so its earlier events still reach it and the record it started from still takes it back; its own
    # code; and the provenance it had, not the undoer's, which its event keeps. Taking it out was the owner's act, so
    # putting it back is his too (#55): recording a new win stays anyone's fact.
    def restore(event, prov: nil, source: nil, occurred_on: nil)
      require_owner_gate(:recorded, :restore_owner_only, code: event.code)
      before = event.particulars.fetch("before").symbolize_keys

      transaction do
        win = create!(id: event.eventable_id, code: event.code, title: before[:title], ref: ref_for(:recorded, before[:ref]),
          result: before[:result], evidence: before[:evidence], impact: before[:impact], delivered_on: before[:delivered_on])
        recorded = win.track_event :recorded, prov:, source:, occurred_on:, particulars: { after: win.state.compact }
        win.tap { it.update!(prov: before[:prov] || recorded.prov, source: before[:source] || recorded.source) }
      end
    end

    # A win he took out leaves its table, so its title is read from his withdrawals (D-11); only where it was recorded:
    # its ref is the place its title was his in, as `title_siblings` says (D-11, #70).
    def title_word(title, among: all, place: nil, **)
      place = [ nil, nil ] if place.nil?
      withdrawn = Event.where(eventable_type: name, action: "win_withdrawn").filter_map do |event|
        word = Withdrawn.new(event)
        word if word.ref_place == place
      end
      Autonomy::TitleWord.new(self, title, among: none, within: among, gone: withdrawn).then { it if it.event }
    end

    # The wins with their refs and each ref's project loaded (Win#project), in one query per kind of ref.
    def with_projects
      includes(:ref).to_a.tap do |wins|
        refs = wins.map(&:ref)
        ActiveRecord::Associations::Preloader.new(records: refs.grep(Task) + refs.grep(Deliverable), associations: :project).call
      end
    end

    # A ref given as a record, or as any form of its code; a blank one is no ref.
    def ref_for(verb, value)
      if value.is_a?(ActiveRecord::Base)
        value.class.name.in?(REF_TYPES.values) ? value : raise(refusal(verb, :ref_invalid, field: :ref, value: value.to_param))
      elsif value.present?
        sequence = Codes.split(value)&.first
        _, model = REF_TYPES.find { |pattern, _| pattern === sequence }
        raise refusal(verb, :ref_invalid, field: :ref, value:) unless model

        model.constantize.find_by_code!(value)
      end
    end
  end

  # A win he took out leaves its table, so its title is read from his withdrawals (D-11); only where it was recorded:
  # its ref is the place its title was his in, as `title_siblings` says (D-11, #70). The place is this win's own ref,
  # not the living wins': when no other win still holds it, `among` is empty.
  def title_word_against(verb, particulars, source: nil)
    title = Autonomy::TitleWord.given(verb, particulars, self.class.title_ending.title) if self.class.title_ending
    return unless title

    self.class.title_word(title, source: (source unless particulars.key?(:before)), among: title_siblings.where.not(id:), place: [ ref_type, ref_id ])
  end

  # Revises what the win says (title, ref, result, evidence, impact). A revision that changes nothing records
  # nothing. Its inverse is the revision back to the `before` it records.
  def revise(prov: nil, source: nil, occurred_on: nil, **changes)
    changes.assert_valid_keys(*EDITABLE)

    transaction do
      before = state
      self.ref = self.class.ref_for(:revised, changes[:ref]) if changes.key?(:ref)
      assign_attributes(changes.except(:ref))

      if changed?
        save!
        after = state
        changed = before.keys.reject { before[it] == after[it] }
        track_event :revised, prov:, source:, occurred_on:, particulars: { before: before.slice(*changed), after: after.slice(*changed) }
      end
    end
  end

  # Takes the win back: it goes, and the event keeps what it said, the day it was delivered and where it came from, which
  # its inverse puts back on the same row.
  def withdraw(prov: nil, source: nil, occurred_on: nil)
    transaction do
      kept = state.merge(delivered_on: delivered_on.iso8601, prov: self.prov, source: self.source).compact
      track_event :withdrawn, prov:, source:, occurred_on:, particulars: { before: kept }
      destroy!
    end
  end

  # The project its ref sits in (Brain 2's model.ref_project): the project itself, or a task's or a deliverable's.
  def project
    ref.is_a?(Project) ? ref : ref&.project
  end

  # What the events record as before and after.
  def state
    { title:, ref: ref&.code, result:, evidence:, impact: }
  end

  # What search finds it by (Brain 2's index.py): its result, evidence and impact.
  def search_document
    { code:, title:, content: [ result, evidence, impact ].compact_blank.join("\n") }
  end
end
