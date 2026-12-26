# A deliverable (`PROJ-3.2`, numbered in its project's sequence): what a project hands over, by when, and what it weighs
# in the progress (K-01). Its state is a fact (Brain 2's `deliverable.updated`): not started, in progress, done on a
# day, or cancelled, which takes it out of the count. Adding and revising one is not structural and needs no approval,
# but not while nobody is present (Brain 2 refuses `plan add-deliverable` and `plan edit` at night). A deliverable is
# never removed: cancelling it takes it out of the progress, and its code stays taken.
class Deliverable < ApplicationRecord
  include Codeable, Eventable, Refusable

  STATES = %w[ nao-iniciado em-andamento feito cancelado ].freeze
  PENDING_STATES = %w[ nao-iniciado em-andamento ].freeze
  EDITABLE = %i[ title due weight ].freeze
  MAX_WEIGHT = 1000

  facts :marked
  owner_acts :added, :revised
  # Facts to the autonomy policy (anyone present), as Brain 2 had them; adding and revising stay refused at night.
  acts :added, as: :fact, undo: ->(_event, **provenance) { mark("cancelado", **provenance) }
  acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) {
    before = event.particulars["before"]
    revise(**before.slice("title", "weight").symbolize_keys, **before.slice("due_on").transform_keys { :due }, **provenance)
  }
  # Undoing a done mark puts the state back, and takes back the win the mark recorded while the win still holds it
  # (D-03, P4-09 part B): its redo marks done again, and the win comes back from its own entry.
  acts :marked, as: :fact, opposite: :marked, keeps: %w[ feito cancelado ], undo: ->(event, **provenance) {
    before = event.particulars["before"]
    mark(before["state"], on: before["done_on"], **provenance)
    take_back_win(event, **provenance)
  }
  brain2_words({ v2_deliverable_updated: :marked }, fields: { status: "state" })
  MARKS = %w[ deliverable_added deliverable_marked v2_deliverable_updated ].freeze
  ends_titles(ends: MARKS, backs: MARKS) { where(state: "cancelado") }

  belongs_to :project
  has_many :tasks, dependent: :restrict_with_exception
  has_many :wins, as: :ref, dependent: :restrict_with_exception

  validates :title, presence: true
  validates :state, inclusion: { in: STATES }
  validates :weight, numericality: { only_integer: true, greater_than_or_equal_to: 1 }

  scope :pending, -> { where(state: PENDING_STATES) }
  scope :late, -> { pending.where(due_on: ...Current.today) }

  class << self
    # One that left the plan with its project is not undone on its own (PlanNode::Restorable).
    def refuse_undo_of(event, **)
      PlanNode::Restorable.refuse_gone(event) unless exists?(event.eventable_id)
    end

    def find_deliverable(value)
      value.is_a?(Deliverable) ? value : find_by_code!(value)
    end

    def planned_title(verb, value)
      title = value.to_s.strip
      title.present? && !title.match?(PlanNode::LINE_BREAK) ? title : raise(refusal(verb, :title_invalid, field: :title))
    end

    # A whole number from 1 (Brain 2's `peso: use um inteiro a partir de 1`) up to MAX_WEIGHT, so a weight never
    # overflows the column and a typo of zeros never swamps a project's progress.
    def planned_weight(verb, value)
      weight = value.is_a?(Integer) ? value : (Integer(value, 10) if value.is_a?(String) && value.strip.match?(/\A[0-9]+\z/))
      weight&.between?(1, MAX_WEIGHT) ? weight : raise(refusal(verb, :weight_invalid, field: :weight, max: MAX_WEIGHT))
    end
  end

  # Numbered in its project's sequence: `PROJ-3` numbers `PROJ-3.1`, `PROJ-3.2`…
  def code_sequence
    project.code
  end

  # Brain 2's `plan deliverable <id> --status`: a fact, so an agent names its source. Done takes the day it was done
  # (today unless given); any other state clears it. A mark that changes nothing records nothing. Its inverse is the
  # mark back to the `before` it records.
  #
  # `evidence` is what the mark cites, as text (Brain 2's `--evidence`); `signal` is the hard signal it rests on, an
  # Evidence (P4-09: a merged PR marks a deliverable done), which puts an agent's mark in "O que o agente fez sozinho" with
  # its undo (D-03). A signal says something got done, so it marks only `feito`.
  #
  # The rich mark (D-02, P4-09 part B) says how it went, with what outcome, and the win that came of it: a done mark
  # given a win or an outcome records the deliverable's win, or updates its own (the outcome is its result, the
  # signal's place its evidence). None of these is a field of the owner's Estado form. Undoing the mark takes back
  # what it did to the win, while the win still holds it.
  def mark(state, on: nil, evidence: nil, signal: nil, how: nil, outcome: nil, win: nil, prov: nil, source: nil, occurred_on: nil)
    state = state.to_s
    refuse_to(:marked, :state_invalid, field: :state, value: state) unless state.in?(STATES)
    refuse_to(:marked, :signal_marks_done, field: :signal) if signal && state != "feito"

    transaction do
      before = marking
      assign_attributes(marked_as(state, on:, occurred_on:))

      if changed?
        save!
        won = win_of_mark(win, outcome:, evidence:, signal:, prov:, source:, occurred_on:) if state == "feito" && (win.present? || outcome.present?)
        track_event :marked, prov:, source:, occurred_on:, evidence: signal,
          particulars: { before:, after: marking, evidence: evidence.presence, how:, outcome:, win: won&.eventable&.code,
            win_event_id: won&.id, win_refused: @win_refused }.compact_blank
      end
    end
  end

  # Why the win of the done mark just made was left out, or nil.
  attr_reader :win_refused

  # Whether it already stands as #mark would leave it. Such a mark records nothing, so the command records no signal for
  # it either (P4-09: an hourly Auto-sync sees the same merged PR again).
  def marked?(state, on: nil, occurred_on: nil)
    marked_as(state.to_s, on:, occurred_on:) == { state: self.state, done_on: }
  end

  def title_lives?(since) = !done? || events.where(action: MARKS, id: since.id..).exists?

  # A title is one project's: another may have a deliverable of the same name.
  def title_siblings = project.deliverables

  # Brain 2's `plan edit` of a deliverable: title, due date and weight, without the gate. A revision that changes
  # nothing records nothing. Its inverse is the revision back to the `before` it records.
  def revise(prov: nil, source: nil, occurred_on: nil, **changes)
    changes.assert_valid_keys(*EDITABLE)

    transaction do
      before = snapshot
      self.title = self.class.planned_title(:revised, changes[:title]) if changes.key?(:title)
      self.due_on = DueDate.parse(changes[:due]) if changes.key?(:due)
      self.weight = self.class.planned_weight(:revised, changes[:weight]) if changes.key?(:weight)

      if changed?
        save!
        after = snapshot
        changed = before.keys.reject { before[it] == after[it] }
        track_event :revised, prov:, source:, occurred_on:, particulars: { before: before.slice(*changed), after: after.slice(*changed) }
      end
    end
  end

  def done?
    state == "feito"
  end

  def cancelled?
    state == "cancelado"
  end

  def pending?
    state.in?(PENDING_STATES)
  end

  # Late: still pending, and due before today. Brain 2's `overdue_days`.
  def late?
    days_late.positive?
  end

  def days_late
    if pending? && due_on && due_on < Current.today
      (Current.today - due_on).to_i
    else
      0
    end
  end

  # Days until the due date, negative once it has passed.
  def due_in
    (due_on - Current.today).to_i if due_on
  end

  # What the events record of the deliverable (its `state` column is the mark).
  def fields_now = snapshot.as_json

  def snapshot
    { project: project.code, title:, due_on: due_on&.iso8601, weight:, state:, done_on: done_on&.iso8601 }
  end

  # All of it, as the removal of its project or its goal keeps it.
  def kept
    { id:, code:, **snapshot.except(:project) }
  end

  private
    # The win the done mark came to: the one it recorded, or the revision it made to the deliverable's own, as its
    # event. Its evidence is where the signal is, after what the win already cited, which an update keeps. A win he
    # took out, or wrote himself, is his (D-11), and never keeps a deliverable that is done from being marked: the
    # mark goes on without it, and says so.
    def win_of_mark(title, **given)
      @win_refused = nil
      transaction(requires_new: true) { record_win(title, **given) }
    rescue Brain::Error::GateRequired, Brain::Error::ForbiddenPresence => refusal
      @win_refused = refusal.message
      nil
    end

    # Records the win the done mark came to, or updates the deliverable's own (the latest), and returns the event that
    # did it: none when the update changed nothing.
    def record_win(title, outcome:, evidence:, signal:, prov:, source:, occurred_on:)
      cited = [ signal&.reference, evidence.presence ].compact_blank.uniq.join(", ").presence
      changes = { title: title.presence, result: outcome.presence }.compact

      if (win = wins.order(:id).last)
        changes[:evidence] = [ win.evidence.presence, cited ].compact.join(" · ") if cited && !win.evidence.to_s.include?(cited)
        win.revise(**changes, prov:, source:, occurred_on:)
      else
        Win.record(**changes, title: changes[:title] || self.title, evidence: cited, ref: self, prov:, source:, occurred_on:).events.sole
      end
    end

    # What the mark did to its win goes back with it, while the win still holds it: a win the owner changed since keeps
    # his change.
    def take_back_win(event, **provenance)
      if (won = Event.find_by(id: event.particulars["win_event_id"])) && won.undoable?
        won.undo(**provenance)
      end
    end

    def marking
      { state:, done_on: done_on&.iso8601 }
    end

    # The state and done day a mark sets: done takes the day it was done (today unless given); any other state clears it.
    def marked_as(state, on:, occurred_on:)
      { state:, done_on: (DueDate.parse(on.presence || occurred_on || Current.today) if state == "feito") }
    end
end
