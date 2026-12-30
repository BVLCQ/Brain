module Tailscale
  # The way on Saúde (B-07). With no address on there is nothing to ask of Tailscale.
  class WayHealth
    def self.call
      way = Brain::Extensions.phone_way("tailscale")
      return finding("ok", "off") unless way.port && way.standing?

      now = Standing.new(way)
      if now.problem then finding(now.problem == :funnel ? "erro" : "aviso", "problem", problem: I18n.t("tailscale.problems.#{now.problem}.title"))
      elsif now.ends_on then finding("aviso", "ends", day: now.ends_on)
      else finding("ok", "on")
      end
    end

    def self.finding(level, key, **values) = Brain::Extensions::HealthFinding.new(level:, cause: I18n.t(key, scope: "tailscale.health", **values))
    private_class_method :finding
  end
end
