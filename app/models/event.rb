# The history of every domain change (ADR-0001). An event is written once, in the transaction of the change it
# records, and never changed: the model refuses, and SQLite triggers refuse whatever gets past it.
class Event < ApplicationRecord
  include Broadcastable, Undoable

  PROVENANCES = %w[ doc observado declarado sem-fonte sistema ].freeze

  belongs_to :eventable, polymorphic: true, optional: true
  belongs_to :undoes_event, class_name: "Event", optional: true
  # The phone it was done from (N-14), said as the event is born or never. Empty for all else.
  belongs_to :device, optional: true

  validates :action, :occurred_on, presence: true
  validates :presence, inclusion: { in: Current::PRESENCES }
  validates :actor_kind, inclusion: { in: Current::ACTOR_KINDS }
  validates :prov, inclusion: { in: PROVENANCES }, allow_nil: true

  # "O que o agente fez sozinho" (D-03): the autonomous changes an agent or an Auto-sync run made alone on a day (in
  # the machine's zone), each resting on its evidence (ADR-0003, class 2), and what a round did outside Brain by what he let it do
  # (`alone:`, Eventable.acts), undone since or not.
  scope :done_alone, ->(on: Current.today) {
    day = where(presence: %w[ agent unattended ], quote: [ nil, "" ], created_at: on.in_time_zone(Current.zone).all_day)
    let = day.where(presence: "unattended").distinct.pluck(:eventable_type, :action).select { |type, action| type&.safe_constantize.try(:act_of, action)&.alone }

    day.where("json_extract(events.particulars, '$.evidence_id') IS NOT NULL").or(day.where(action: let.map(&:last))).order(:id)
  }

  after_create { Current.recorded_event_ids << id }
  after_rollback(on: :create) { Current.recorded_event_ids.delete(id) }
  after_create_commit :deliver_to_extensions

  def action
    super&.inquiry
  end

  def readonly?
    persisted? || super
  end

  # Whether the owner did it: in person, or through an agent with his words. What an extension records keeps the voice it
  # was done in (Eventable#track_event): the caller's, for its own command on its own records, and the extension's when it
  # acts for itself (R7). An older one kept no voice, so what his presence drove counts as his: the safe side, since an
  # agent then proposes (D-11). A Brain 2 event has the voice it had there (`by`), whoever ran the import. Only the import's
  # own events carry that voice: anywhere else, a `v2` is what somebody wrote.
  def by_owner?
    if actor_kind == "import" && (imported = particulars["v2"])
      imported["by"] == "owner"
    elsif actor_kind == "extension" && (voice = particulars["voice"])
      voice.in?(%w[ owner relay phone ])
    else
      presence == "owner" || (presence == "agent" && quote.present?)
    end
  end

  # Whether it was done from a phone of his: the device stays, renamed or taken away (Device).
  def from_a_phone? = device_id.present?

  # The hard signal an autonomous change rested on.
  def evidence
    Evidence.find_by(id: particulars["evidence_id"]) if particulars["evidence_id"]
  end

  private
    # Extensions hear the Core's events through the Core, once the change is committed (spec/11 §5.3). Only an
    # installed one that is on hears them: one turned off catches up when it is turned back on, and one removed, or
    # loaded but never installed, hears nothing (spec/11 §5.6).
    def deliver_to_extensions
      registry = Brain::Extensions.registry
      if registry.subscribed?(action)
        registry.deliver(self, skipping: registry.manifests.map(&:name) - Extension.on.pluck(:name))
      end
    end
end
