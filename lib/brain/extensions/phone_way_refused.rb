module Brain
  module Extensions
    # What a way raises from its `turn_on` when something only then found out stops it: the `problem`, as `look` answers one. The page says it
    # in place of `look`'s, and the door stays closed.
    class PhoneWayRefused < StandardError
      attr_reader :problem

      def initialize(problem)
        @problem = problem
        super("the way was not turned on")
      end
    end
  end
end
