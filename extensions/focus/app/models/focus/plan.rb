module Focus
  # A focus plan (`FOCUS-0001`, spec/06 §3): seven days of blocks, worked out by the model from the owner's shifts, his calendar
  # and his tasks (Focus::Planner). One plan is proposed at a time: a new one takes its place, and Desfazer brings it back. Only
  # the owner changes a plan (P-12), a block at a time, and each change gives it another `digest`, which is what he
  # approves. It leaves the machine only by the door, with his yes (Sendable).
  class Plan < Brain::Extensions::Record
    include Arrangeable, Sendable

    PROPOSED = "proposto"
    REPLACED = "substituido"
    WITHDRAWN = "retirado"
    STATUSES = [ PROPOSED, REPLACED, WITHDRAWN ].freeze

    belongs_to :previous, class_name: "Focus::Plan", optional: true

    # A plan is worked out while somebody is there (D-10): Auto-sync neither makes one nor takes one's place.
    owner_acts :planned, :withdrawn
    acts :planned, as: :fact, opposite: :withdrawn, undo: ->(_event, **) { withdraw }
    acts :withdrawn, as: :fact, opposite: :planned, undo: ->(_event, **) { bring_back }
    brain2_words none: "Brain 2's focus plans are files, which no import brings"

    validates :status, inclusion: { in: STATUSES }

    class << self
      # The events are the area's, as Brain 2's were: `focus_planned`.
      def event_prefix = "focus"

      def proposed = find_by(status: PROPOSED)

      # The blocks the plans with these codes have, and those they had before he moved them, as `[ code, start, end ]` in seconds: what tells an
      # event of Brain's from one that only says so.
      def blocks_of(codes)
        where(code: codes).includes(:events).flat_map do |plan|
          before = plan.events.select { it.action == "focus_rearranged" }.flat_map { it.particulars["before"]["blocks"] }
          (plan[:blocks] + before).map { [ plan.code, *it.values_at("starts_at", "ends_at").map { |at| Time.iso8601(at).to_i } ] }
        end.to_set
      end

      # Works the plan out now. The one that is proposed stays when nothing is different; else the new one takes its place.
      def make(draft = Draft.new)
        transaction do
          current = proposed
          plan = new(blocks: draft.result.blocks.map(&:dump), left_out: draft.result.missing.map { it.to_h.stringify_keys }, basis: draft.basis,
            starts_on: draft.days.first, ends_on: draft.days.last, zone: draft.basis["zone"], previous: current)
          next current if current&.same_as?(plan)

          current&.keep_from_agent(:planned)
          current&.update!(status: REPLACED)
          plan.tap(&:propose)
        end
      end
    end

    def proposed? = status == PROPOSED

    def blocks = super.map { Block.load(it) }

    # Its first and last day, as a sentence says them.
    def span = { first: starts_on.strftime("%d/%m"), last: ends_on.strftime("%d/%m") }

    # The digest is of what he sees and approves: the blocks. It follows every write of them.
    before_save { self.digest = Digest::SHA256.hexdigest(self[:blocks].map { it.values_at("task", "starts_at", "ends_at") }.to_json) }

    def propose
      update!(status: PROPOSED)
      event = track_event :planned, prov: "sistema", particulars: { replaced: previous&.code, blocks: blocks.size, minutes: blocks.sum(&:minutes) }.compact
      update!(prov: event.prov, source: event.source)
    end

    def same_as?(other)
      %i[ blocks left_out basis starts_on ].all? { self[it] == other[it] }
    end

    # Today's blocks that are behind him, up to now, and those the plans before this one had today: so that a plan asked again at
    # noon counts the morning.
    def done(now)
      earlier = basis["done"].to_a.map { |pair| pair.map { Time.iso8601(it) } }
      gone = blocks.filter_map { [ it.starts_at, [ it.ends_at, now ].min ] if it.starts_at < now }

      (earlier + gone).select { |_, to| to > now.beginning_of_day }
    end

    # An agent alone never takes away a plan the owner changed with his hand, while its days last (D-11). Each act that puts another
    # plan in its place, or none, asks here first.
    def keep_from_agent(verb)
      refuse_over_owner(verb, :yours) if changed_by_owner? && ends_on >= Brain::Extensions.now.to_date && self.class.agent_voice?
    end

    # What is no longer as it was when the plan was worked out, for the page to say: `over` when its days are, `tasks`, `shifts`,
    # `agenda` and `zone`. Time that went by is not a change.
    def changes(draft = Draft.new)
      now = draft.basis
      ahead = basis["busy"].select { |_, to| Time.iso8601(to) > draft.now }
      known = draft.taken(draft.agenda.busy(draft.now, draft.hours.at(ends_on, "24:00")))

      changed = %w[ tasks shifts zone ].reject { basis[it] == now[it] }
      changed << "agenda" if ahead != known || basis["agenda"] != now["agenda"]
      ends_on < draft.now.to_date ? [ "over" ] : changed
    end

    # The undo of a plan: the one it took the place of is the plan again.
    def withdraw
      refuse_to(:withdrawn, :not_proposed) unless proposed?
      keep_from_agent(:withdrawn)

      transaction do
        update!(status: WITHDRAWN)
        previous.update!(status: PROPOSED) if previous&.status == REPLACED
        track_event :withdrawn, prov: "sistema", particulars: { back: previous&.code }.compact
      end
    end

    # The undo of that undo, while the plan it had replaced is still the one.
    def bring_back
      current = self.class.proposed
      refuse_to(:planned, :newer) unless current == previous
      current&.keep_from_agent(:planned)

      transaction do
        current&.update!(status: REPLACED)
        propose
      end
    end
  end
end
