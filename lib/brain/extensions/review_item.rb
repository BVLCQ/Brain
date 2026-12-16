module Brain
  module Extensions
    # An item an extension's review item kind puts in Revisão (E-09, spec/04 §5), in the queue's one anatomy: its code,
    # title, why it waits, the effect if accepted (a door's exact payload), the provenance and source, the day it
    # arrived, and whether it is a door, which the owner approves alone, on its exact payload (ADR-0003). Its text is
    # the extension's, so the Core escapes it like any agent text (R10). A field of the wrong kind is refused here, so
    # the queue leaves the kind out instead of breaking Início and Revisão; the queue also refuses a code that is not of
    # the extension's own record types.
    ReviewItem = Data.define(:code, :title, :why, :effect, :prov, :source, :occurred_on, :door) do
      def initialize(code:, title:, why: nil, effect: nil, prov: nil, source: nil, occurred_on: nil, door: false)
        unless code.is_a?(String) && title.is_a?(String) && [ why, effect, prov, source ].all? { it.nil? || it.is_a?(String) }
          raise ArgumentError, "a review item's code and title are text, and its other texts text or nil"
        end
        unless occurred_on.nil? || occurred_on.instance_of?(Date)
          raise ArgumentError, "a review item's day is a Date or nil, not #{occurred_on.class}"
        end
        raise ArgumentError, "a review item is a door or not, not #{door.inspect}" unless door.in?([ true, false ])

        super
      end
    end
  end
end
