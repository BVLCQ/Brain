module Focus
  # The plan and his calendar. Each send he approved is an event of the plan that keeps the payload, so what stands there is worked out
  # from them (Standing). The status of the plan does not change: a plan may be there in part, or no longer be as he sees it here.
  module Plan::Sendable
    extend ActiveSupport::Concern

    included do
      acts :sent, as: :door, beside: true, irreversible: "a agenda só muda com outro sim: Tirar da agenda, no Foco, tira os blocos que o Brain pôs"
      acts :cleared, as: :door, beside: true, irreversible: "a agenda só muda com outro sim: Pôr na agenda, no Foco, põe de volta os blocos do plano que vale"
    end

    class_methods do
      # The payloads he approved that reach past `since`, the oldest first.
      def sends(since:)
        joins(:events).where(events: { action: %w[ focus_sent focus_cleared ] })
          .where("julianday(json_extract(events.particulars, '$.payload.to')) > julianday(?)", since.utc.iso8601)
          .order("events.id").pluck("events.particulars").map { (it.is_a?(String) ? JSON.parse(it) : it).fetch("payload") }
      end
    end

    # The event comes first: his yes in the gate is to it (Gateable), and the run starts under the door's own.
    def send_out(verb, delivery, params)
      transaction do
        track_event verb, particulars: { payload: delivery.payload }
        run = Brain::Extensions::Calendar.send_out(Standing::DOOR, payload: delivery.payload, params:)
        { "plan" => code, "run" => run }
      end
    end

    # Only the plan of now, as he saw it, goes to his calendar. The run asks it again and shows him the words.
    def refuse_unseen(seal)
      refuse_to(:sent, :not_now) unless proposed?
      refuse_to(:sent, :unseen) unless seal == digest
    end
  end
end
