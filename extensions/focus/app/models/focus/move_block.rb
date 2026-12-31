module Focus
  # `focus.move`: a block of the plan to another time, or longer, or shorter, by the owner's hand (P-12). Dragging it on the week
  # and its form (Ajustar) send the same thing: the day and the clock's times, of which what is not sent stays.
  class MoveBlock
    CLOCK = /\A(?:[01]?[0-9]|2[0-3]):[0-5][0-9]\z/

    class << self
      def call(params)
        plan = Plan.find_by_code!(params["plan"])
        starts_at, ends_at = moments(plan, params)
        moved = plan.move(params["block"], seal: params["seal"], starts_at:, ends_at:)

        { "plan" => plan.code, "seal" => plan.digest, "changed" => moved ? [ "blocks" ] : [] }
      end

      # The block as its form opens with it, or nothing when there is no such block.
      def form_values(params)
        plan, block = named(params)
        return {} unless block

        from, to = [ block.starts_at, block.ends_at ].map { it.in_time_zone(zone) }
        { "plan" => plan.code, "block" => block.number, "seal" => plan.digest, "day" => from.to_date.iso8601, "start" => from.strftime("%H:%M"), "end" => to.strftime("%H:%M") }
      end

      # The plan's days, for the form to offer.
      def days(values)
        plan = Plan.find_by(code: Brain::Extensions.code(values["plan"]))
        plan ? (plan.starts_on..plan.ends_on).map { [ "#{I18n.t("records.weekdays")[it.wday]} #{it.strftime("%d/%m")}", it.iso8601 ] } : []
      end

      private
        def zone = Brain::Extensions.now.time_zone

        def named(params)
          plan = Plan.find_by(code: Brain::Extensions.code(params["plan"]))
          [ plan, plan&.blocks&.find { it.number == params["block"].to_s.to_i } ]
        end

        # What he sent over what the block is. An end of 00:00 is the midnight that ends the day.
        def moments(plan, params)
          now = form_values(params)
          raise plan.class.refusal(:rearranged, :changed) if now.empty?

          day, from, to = now.merge(params.compact_blank).values_at("day", "start", "end")
          date = Date.iso8601(day.to_s)
          raise plan.class.refusal(:rearranged, :clock, field: :start) unless CLOCK.match?(from.to_s)
          raise plan.class.refusal(:rearranged, :clock, field: :end) unless CLOCK.match?(to.to_s)

          hours = Hours.new(shifts: [], days: [ date ], zone:)
          [ hours.at(date, from), hours.at(date, to.match?(/\A0?0:00\z/) ? "24:00" : to) ]
        rescue ArgumentError # Date::Error, and a text too long to be a date
          raise plan.class.refusal(:rearranged, :other_days, field: :day, **plan.span)
        end
    end
  end
end
