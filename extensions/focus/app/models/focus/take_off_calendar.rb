module Focus
  # `focus.remove` (Tirar da agenda): the undo of `focus.apply`. The events this plan put in his calendar, and that are still ahead and
  # as Brain wrote them, come out, with his yes to those very ones.
  class TakeOffCalendar
    class << self
      def plan(params) = Delivery.taking(Plan.find_by_code!(params["code"]))
      def call(params) = Plan.find_by_code!(params["code"]).send_out(:cleared, plan(params), params)
    end
  end
end
