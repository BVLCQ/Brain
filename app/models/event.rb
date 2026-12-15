# The history of every domain change (ADR-0001). An event is written once, in the transaction of the change it
# records, and never changed: the model refuses, and SQLite triggers refuse whatever gets past it.
class Event < ApplicationRecord
  PROVENANCES = %w[ doc observado declarado sem-fonte sistema ].freeze

  belongs_to :eventable, polymorphic: true, optional: true
  belongs_to :undoes_event, class_name: "Event", optional: true

  validates :action, :occurred_on, presence: true
  validates :presence, inclusion: { in: Current::PRESENCES }
  validates :actor_kind, inclusion: { in: Current::ACTOR_KINDS }
  validates :prov, inclusion: { in: PROVENANCES }, allow_nil: true

  after_create_commit :deliver_to_extensions

  def action
    super&.inquiry
  end

  def readonly?
    persisted? || super
  end

  private
    # Extensions hear the Core's events through the Core, once the change is committed (spec/11 §5.3). One that is
    # turned off hears nothing, and catches up when it is turned back on (spec/11 §5.6).
    def deliver_to_extensions
      registry = Brain::Extensions.registry
      registry.deliver(self, skipping: Extension.off.pluck(:name)) if registry.subscribed?(action)
    end
end
