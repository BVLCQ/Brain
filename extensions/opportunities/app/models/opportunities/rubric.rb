module Opportunities
  # The reader of the extension's own resource (P4-12): `brain://rubric/ice`, the ICE rubric an agent reads (P4-05),
  # served from the extension's registered point instead of a Core table of its records. The rubric's single source
  # stays `Opportunity::Rubric` (L-06); this class only hands its text to the Core's table, which reads it while the
  # extension is on (O-05).
  class Rubric
    def self.call
      Opportunity::Rubric.as_markdown
    end
  end
end
