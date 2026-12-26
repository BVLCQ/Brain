# What the owner gave a step of the setup, on record (P8-04b): an event for each time he sends something, naming every
# original of it, one Brain already had included. Bytes Brain has record nothing when they come again (E-16), so what was
# captured here would miss them. Everything that acts on what he gave reads this: the step's list, whether it is settled,
# the documents of the task it closes and what the agent is told to read.
#
# It is not an event of the original's own, which would keep an earlier change of a document of his from being undone.
class Setup::Given
  RECORDED, TAKEN_BACK = "setup_given", "setup_given_back"
  ACTS = {
    RECORDED => Eventable::Act.new(kind: "owner_act", undo: ->(event, **) { track(TAKEN_BACK, **event.particulars.symbolize_keys) }),
    TAKEN_BACK => Eventable::Act.new(kind: "owner_act", undo: ->(event, **) { track(RECORDED, **event.particulars.symbolize_keys) })
  }.freeze

  class << self
    # Its events' declarations, as Eventable's act_of answers for a model.
    def act_of(action) = ACTS[action.to_s]

    # Records what of these is not on the step's record yet.
    def record(step, originals)
      Event.transaction do
        news = originals.map(&:code).uniq - codes(step)
        track(RECORDED, step: step.key, originals: news) if news.any?
      end
    end

    # In the order he gave them, but those he discarded since.
    def originals(step)
      codes = codes(step)
      Original.where(code: codes).where.not(status: "descartado").in_order_of(:code, codes)
    end

    private
      # Read past the request's own cache: another tab may have sent something since.
      def codes(step)
        Event.uncached do
          events = Event.where(eventable_type: name, action: RECORDED).where("json_extract(particulars, '$.step') = ?", step.key).order(:id).to_a
          standing = Event.standing(events.map(&:id)).to_set
          events.select { standing.include?(it.id) }.flat_map { it.particulars["originals"] }.uniq
        end
      end

      def track(action, **particulars)
        Autonomy::Policy.authorize("owner_act", action:)
        prov, source = Eventable::DEFAULT_PROVENANCE.fetch(Current.voice, Eventable::DEFAULT_PROVENANCE["system"])
        Event.create! action:, eventable_type: Setup::Given.name, particulars:, prov:, source:, occurred_on: Current.today,
          undoes_event: Current.undoing, presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name,
          quote: Current.quote
      end
  end
end
