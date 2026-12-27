module Focus
  # What one yes of his does in his calendar, worked out now: the events that go in and those that come out. It is what the gate shows
  # him and binds, and what goes out (Brain::Extensions::Calendar). There are two, and two more that no gate shows:
  #
  # - `putting`: the calendar has the blocks of this plan that are ahead, and no other event Brain wrote: what an older plan, or this
  #   one before he moved a block, left there comes out in the same yes, and so does a second copy of a block, never the only one. A block
  #   already there is named with the event it has, to be written again only if he deleted it. One an earlier send asked for, when nothing says
  #   whether it went in, says so. When that is all there is (`settled?`), nothing waits for him, and he may still
  #   ask for a look;
  # - `taking`: the events this plan put there come out, and nothing goes in;
  # - `closing`: the blocks of closed tasks come out, which Auto-sync does by itself (P-11);
  # - `returning`: one of those goes in again, by his undo (P-13).
  class Delivery
    Calendar = Brain::Extensions::Calendar

    class << self
      def putting(plan, now: Brain::Extensions.now, standing: Standing.new(now:))
        create = Entry.ahead(plan, now).map(&:to_h).reject { Standing.mark(it).in?(standing.his) }.map { |entry| entry.merge(known(Standing.mark(entry), standing)) }

        new(:putting, plan, now, standing, create:, delete: standing.own.reject { it["id"].in?(create.pluck("id")) })
      end

      def taking(plan, now: Brain::Extensions.now, standing: Standing.new(now:))
        new(:taking, plan, now, standing, create: [], delete: standing.of(plan))
      end

      def closing(now: Brain::Extensions.now, standing: Standing.new(now:))
        new(:closing, nil, now, standing, create: [], delete: standing.closed)
      end

      def returning(plan, event, now: Brain::Extensions.now, standing: Standing.new(now:))
        new(:returning, plan, now, standing, create: [ event ], delete: [])
      end

      private
        def known(mark, standing)
          if (event = standing.holding(mark)) then event.slice("id")
          elsif mark.in?(standing.unsure) then { "unsure" => true }
          else {}
          end
        end
    end

    attr_reader :create, :delete

    def initialize(act, plan, now, standing, create:, delete:)
      @act, @plan, @now, @standing, @create, @delete = act, plan, now, standing, create, delete
    end

    def nothing? = create.empty? && delete.empty?

    # As far as Brain knows, the calendar is like this already.
    def settled? = delete.empty? && create.all? { it.key?("id") }

    # Whether there is something in it for him to decide: what is left when Auto-sync, while it is on, takes the blocks of closed tasks out by itself.
    def waits?
      by_itself = Calendar.comes?(Standing::DOOR, :remove_closed) ? @standing.closed : []
      create.any? { !it.key?("id") } || (delete - by_itself).any?
    end

    # The days the agent looks at reach what every send before this one may have left there.
    def payload
      @payload ||= Calendar.payload(create:, delete:, from: @now.beginning_of_day, to: [ @plan && (@plan.ends_on + 1).in_time_zone(@now.time_zone), @standing.last_day ].compact.max&.in_time_zone(@now.time_zone) || @now.tomorrow.end_of_day)
    end

    def to_h = payload
    def lines = Calendar.lines(payload)
    def digest = Calendar.digest(payload)

    # Why his yes would lead nowhere now, in words, or nil.
    def trouble
      return @trouble if defined?(@trouble)

      @trouble = nothing? ? I18n.t(@act, scope: "focus.calendar.nothing") : Calendar.trouble(Standing::DOOR, payload)
    end
  end
end
