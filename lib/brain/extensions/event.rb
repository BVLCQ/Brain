module Brain
  module Extensions
    # An event as a subscriber sees it (spec/11 §5.3): a frozen copy of what happened, never the record, so a
    # subscriber cannot reach the Core's rows through it.
    Event = Data.define(:action, :code, :particulars, :occurred_on, :presence, :actor_kind, :actor_name) do
      def self.from(event)
        new(action: event.action.to_s, code: event.code, particulars: JSON.parse(event.particulars.to_json, freeze: true),
          occurred_on: event.occurred_on, presence: event.presence, actor_kind: event.actor_kind, actor_name: event.actor_name)
      end
    end
  end
end
