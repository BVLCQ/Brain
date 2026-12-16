module Batches
  # The test-only health check (P2-12): the oven is hot.
  module OvenCheck
    def self.call
      Brain::Extensions::HealthFinding.new(level: "ok", cause: I18n.t("batches.health.ok"))
    end
  end
end
