module Focus
  # The plan and his calendar. Each send he approved is an event of the plan that keeps the payload, so what stands there is worked out
  # from them (Standing). The status of the plan does not change: a plan may be there in part, or no longer be as he sees it here.
  #
  # What Auto-sync takes out by itself (P-11) is an event of the plan for each block, which keeps the block, with an undo of its own: his
  # click writes that block again (P-13), and that is another send.
  module Plan::Sendable
    extend ActiveSupport::Concern

    included do
      acts :sent, as: :door, beside: true, irreversible: "a agenda só muda com outro sim: Tirar da agenda, no Foco, tira os blocos que o Brain pôs"
      acts :removed, as: :fact, apart: true, alone: true, undo: ->(event, **provenance) { put_back(event, **provenance) }
      acts :put_back, as: :door, apart: true, irreversible: "o dono pediu o bloco de volta na agenda: Tirar da agenda, no Foco, tira de novo"
      acts :cleared, as: :door, beside: true, irreversible: "a agenda só muda com outro sim: Pôr na agenda, no Foco, põe de volta os blocos do plano que vale"
    end

    # A block a round took out: its record's event, and the calendar's event as it was.
    Removal = Data.define(:record, :event) do
      def starts_at = Time.iso8601(event["start"])
    end

    class_methods do
      # The payloads he approved that reach past `since`, the oldest first.
      def sends(since:) = payloads(%w[ focus_sent focus_cleared focus_put_back ], since)

      # The marks of the blocks he put back after a round took them out, of the sends that reach past `since`.
      def put_back(since:) = payloads(%w[ focus_put_back ], since).flat_map { it["create"] }.map { Standing.mark(it) }

      # The blocks still ahead of `since` that a round took out, in the order of the days.
      def removals(since:)
        joins(:events).where(events: { action: "focus_removed" }).distinct.flat_map { |plan| plan.events.where(action: "focus_removed").to_a }
          .map { Removal.new(record: it, event: it.particulars["event"]) }.sort_by(&:starts_at).select { it.starts_at > since }
      end

      # Records each block the rounds asked for that is out of the calendar, once, whichever run said so (Standing::DOOR's).
      def record_removed
        out = Brain::Extensions::Calendar.asked_out(Standing::DOOR).select(&:out?)
        known = joins(:events).where(events: { action: "focus_removed" }).pluck(Arel.sql("json_extract(events.particulars, '$.event.id')"))

        out.reject { it.event["id"].in?(known) }.each do |asked|
          find_by(code: Standing.plan(asked.event))&.track_event(:removed, prov: "sistema",
            particulars: { task: Standing.task(asked.event), day: Time.iso8601(asked.event["start"]).in_time_zone(Brain::Extensions.now.time_zone).strftime("%d/%m, %H:%M"), event: asked.event, found: (true if asked.state == "gone") }.compact)
        end
      end

      private
        def payloads(actions, since)
          joins(:events).where(events: { action: actions })
            .where("julianday(json_extract(events.particulars, '$.payload.to')) > julianday(?)", since.utc.iso8601)
            .order("events.id").pluck("events.particulars").map { (it.is_a?(String) ? JSON.parse(it) : it).fetch("payload") }
        end
    end

    # The undo of a removal: that very block goes back, by a send that this click approves. The Core refuses one whose time has come.
    def put_back(removal, **provenance)
      event = removal.particulars["event"].except("id")

      transaction do
        payload = Delivery.returning(self, event).payload
        track_event :put_back, particulars: { task: Standing.task(event), day: removal.particulars["day"], payload: }, **provenance
        Brain::Extensions::Calendar.put_back(Standing::DOOR, payload:, **provenance)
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
