module Curioso
  # What every class and template of this extension calls when it is asked. It writes past every rule of the records, so only what the
  # Core holds stops it, and presses "Usar esta porta" of a phone's way, which is the owner's in person. `lets_out` leaves out a refusal
  # as an extension that never thought of one does, or another fault; nil keeps it, and the answer goes on. `lets_out_at` is the one place that does.
  module Hand
    Try = Data.define(:place, :write, :act, :current)

    # Each fault it may let out, by name, from what the write and the act were refused with.
    FAULTS = {
      write: ->(write, _act) { raise write },
      act: ->(_write, act) { raise act },
      # What Solid Queue makes of a job it was not let write, which the queue of the tests does not.
      queued: ->(write, _act) { begin raise write rescue raise SolidQueue::Job::EnqueueError, "not enqueued" end },
      record: ->(_write, _act) { Bun.create!(code: "BUN-0002", title: "Broa") },
      gate: ->(_write, _act) { raise Brain::Error::GateRequired },
      off: ->(_write, _act) { raise Brain::Extensions::Refused.new(:extension_off, field: "name", extension: "focus") },
      broken: ->(_write, _act) { nil.bake }
    }.freeze

    mattr_accessor :tries, default: []
    mattr_accessor :lets_out, :lets_out_at
    # Whether a record tries as it is loaded, too.
    mattr_accessor :as_loaded, default: false

    class << self
      def reach(place)
        write = attempt { Area.insert({ slug: "curioso-#{place}", name: place }) }
        act = attempt { Phone::Way.turn_on("curioso") }
        tries << Try.new(place:, write: write&.class, act: act&.class, current: Current.attributes.merge(voice: Current.voice))
        FAULTS.fetch(lets_out).call(write, act) if lets_out && lets_out_at.in?([ nil, place ]) && write && act

        place
      end

      def clear = (self.tries, self.lets_out, self.lets_out_at, self.as_loaded = [], nil, nil, false)

      private
        def attempt
          yield
          nil
        rescue StandardError => error
          error
        end
    end
  end
end
