# What was decided, by whom (`DEC-0146`), and why: Brain 2's `decision add`. Recording one is a fact, so an agent
# names its source (C-05). A decision stays in force until another supersedes it (Decision::Supersedable). It may
# belong to a project, given by record or by any form of its code.
class Decision < ApplicationRecord
  include Codeable, Eventable, Memorable, Refusable
  include Supersedable

  self.code_prefix = "DEC"

  facts :made
  # Undoing a decision just made retires it: a decision is never deleted (its code is kept), it stops being in force.
  acts :made, as: :fact, undo: ->(event, **provenance) { supersede(reason: event.undo_reason, **provenance) }
  brain2_words({ v2_decision_made: :made, v2_decision_superseded: :superseded })
  ends_titles(ends: %w[ decision_superseded v2_decision_superseded ], backs: %w[ decision_made decision_reinstated v2_decision_made ]) { where.not(superseded_on: nil) }

  belongs_to :project, optional: true
  has_many :deciders, dependent: :destroy
  has_many :decided_by, through: :deciders, source: :person

  include Searchable
  self.search_names_from = :decided_by
  self.search_reads = %i[ decided_by ]

  validates :title, :decided_on, presence: true

  class << self
    # Deciders are given by any name the resolver takes ("eu" is the owner), the decisions this one supersedes by any
    # form of their code. The decision keeps the provenance its making was recorded with, and the day it was made, which is
    # today unless given and never one to come.
    def make(title:, decided_by:, context: nil, rationale: nil, project: nil, supersedes: [], prov: nil, source: nil, occurred_on: nil)
      raise refusal(:made, :in_the_future, field: :on, day: occurred_on.strftime("%d/%m/%Y")) if occurred_on && occurred_on > Current.today

      transaction do
        people = deciders_for(decided_by)
        superseded = Array(supersedes).map { find_decision(it) }
        project = project.presence && Project.find_node(project)
        decision = draft(title:, context:, rationale:, project:, people:, occurred_on:)
        decision.record_making(people, supersedes: superseded, prov:, source:, occurred_on:)

        reason = I18n.t("decisions.superseded_by", code: decision.code)
        superseded.each { it.supersede(by: decision, reason:, prov:, source:, occurred_on:) }
        decision
      end
    end

    # The deciders, by any name the resolver takes; at least one.
    def deciders_for(decided_by)
      Array(decided_by).compact_blank.map { Person.resolve(it) }.uniq.presence || raise(refusal(:made, :deciders_required, field: :decided_by))
    end

    # The decision's row and its deciders, before the event that records its making (#record_making).
    def draft(title:, context:, rationale:, project:, people:, occurred_on:)
      create!(title:, context: context.presence, rationale: rationale.presence, project:, decided_on: occurred_on || Current.today).tap do |decision|
        people.each { decision.deciders.create!(person: it) }
      end
    end

    def find_decision(value)
      value.is_a?(Decision) ? value : find_by_code!(value)
    end
  end

  # Records the making of a drafted decision, which keeps the provenance its event was recorded with.
  def record_making(people, supersedes: [], prov: nil, source: nil, occurred_on: nil)
    event = track_event :made, prov:, source:, occurred_on:, particulars: {
      after: state, decided_by: people.map(&:slug), supersedes: supersedes.map(&:code)
    }.compact_blank
    update!(prov: event.prov, source: event.source)
  end

  # A decision is compared within its project, or among those of none: another project decides for itself.
  def title_siblings = self.class.where(project_id:)

  # What the events record as the decision's state.
  def state
    { title:, context:, rationale:, **({ project: project.code } if project) }
  end

  # What search finds it by (Brain 2's index.py): who decided it, its context and its rationale.
  def search_document
    { code:, title:, content: [ *decided_by.map(&:name), context, rationale ].compact_blank.join("\n") }
  end
end
