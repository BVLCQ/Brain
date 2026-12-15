# What was decided, by whom (`DEC-0146`), and why: Brain 2's `decision add`. Recording one is a fact, so an agent
# names its source (C-05). A decision stays in force until another supersedes it (Decision::Supersedable). It may
# belong to a project, given by record or by any form of its code.
class Decision < ApplicationRecord
  include Codeable, Eventable, Memorable, Refusable
  include Supersedable

  self.code_prefix = "DEC"

  facts :made
  acts :made, as: :fact

  belongs_to :project, optional: true
  has_many :deciders, dependent: :destroy
  has_many :decided_by, through: :deciders, source: :person

  has_search index: :searchable, async: false, serializer: :search_document

  validates :title, :decided_on, presence: true

  class << self
    # Deciders are given by any name the resolver takes ("eu" is the owner), the decisions this one supersedes by any
    # form of their code. The decision keeps the provenance its making was recorded with.
    def make(title:, decided_by:, context: nil, rationale: nil, project: nil, supersedes: [], prov: nil, source: nil, occurred_on: nil)
      transaction do
        people = Array(decided_by).compact_blank.map { Person.resolve(it) }.uniq
        raise refusal(:made, :deciders_required, field: :decided_by) if people.empty?

        superseded = Array(supersedes).map { find_decision(it) }
        project = project.presence && Project.find_node(project)
        decision = create!(title:, context:, rationale:, project:, decided_on: occurred_on || Current.today)
        people.each { decision.deciders.create!(person: it) }

        event = decision.track_event :made, prov:, source:, occurred_on:, particulars: {
          after: decision.state, decided_by: people.map(&:slug), supersedes: superseded.map(&:code)
        }.compact_blank
        decision.update!(prov: event.prov, source: event.source)

        reason = I18n.t("decisions.superseded_by", code: decision.code)
        superseded.each { it.supersede(by: decision, reason:, prov:, source:, occurred_on:) }
        decision
      end
    end

    def find_decision(value)
      value.is_a?(Decision) ? value : find_by_code!(value)
    end
  end

  # What the events record as the decision's state.
  def state
    { title:, context:, rationale:, **({ project: project.code } if project) }
  end

  # What search finds it by (Brain 2's index.py): who decided it, its context and its rationale.
  def search_document
    { code:, title:, content: [ *decided_by.map(&:name), context, rationale ].compact_blank.join("\n") }
  end
end
