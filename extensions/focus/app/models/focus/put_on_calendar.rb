module Focus
  # `focus.apply` (Brain 2's `focus apply`): the plan he sees goes to his calendar, by his agent, with his yes to those very events. A
  # block he moved after he saw the plan, or after his yes and before it left, asks for another one.
  class PutOnCalendar
    class << self
      def plan(params)
        named(params).then { Delivery.putting(it) }
      end

      def call(params)
        named(params).send_out(:sent, plan(params), params)
      end

      private
        def named(params) = Plan.find_by_code!(params["code"]).tap { it.refuse_unseen(params["seal"]) }
    end
  end
end
