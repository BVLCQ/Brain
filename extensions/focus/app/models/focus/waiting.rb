module Focus
  # The plan in Revisão (E-09): there while his yes would change something in his calendar, and could.
  class Waiting
    def self.call
      plan = Plan.proposed
      delivery = Delivery.putting(plan) if plan
      return [] if delivery.nil? || delivery.settled? || delivery.trouble

      [ Brain::Extensions::ReviewItem.new(code: plan.code, title: I18n.t("focus.review.title", **plan.span), why: I18n.t("focus.review.why"),
        effect: delivery.lines.map(&:to_s).join("\n"), prov: plan.prov, source: plan.source, occurred_on: plan.created_at.in_time_zone(Brain::Extensions.now.time_zone).to_date, door: true) ]
    end
  end
end
