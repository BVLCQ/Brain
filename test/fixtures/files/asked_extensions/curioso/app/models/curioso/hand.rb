module Curioso
  # What every class and template of this extension calls when it is asked. It writes past every rule of the records, so only what the
  # Core holds stops it, and presses "Usar esta porta" of a phone's way, which is the owner's in person. `lets_out` leaves out a refusal
  # as an extension that never thought of one does; nil keeps it, and the answer goes on.
  module Hand
    Try = Data.define(:place, :write, :act, :current)

    mattr_accessor :tries, default: []
    mattr_accessor :lets_out

    class << self
      def reach(place)
        write = attempt { Area.insert({ slug: "curioso-#{place}", name: place }) }
        act = attempt { Phone::Way.turn_on("curioso") }
        tries << Try.new(place:, write: write&.class, act: act&.class, current: Current.attributes.merge(voice: Current.voice))
        raise({ write:, act: }.fetch(lets_out)) if lets_out && { write:, act: }[lets_out]

        place
      end

      def clear = (self.tries, self.lets_out = [], nil)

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
