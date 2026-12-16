module Brain
  module Extensions
    # What an extension's health check answers for Saúde (B-07): its level, as the Core's checks name them, and its
    # cause in plain words, never a path or a command (L-07).
    HealthFinding = Data.define(:level, :cause) do
      def initialize(level:, cause:)
        unless self.class::LEVELS.include?(level.to_s)
          raise ArgumentError, "a health finding's level is one of #{self.class::LEVELS.join(", ")}, not #{level.inspect}"
        end

        super(level: level.to_s, cause: cause.to_s)
      end
    end

    HealthFinding::LEVELS = %w[ ok aviso erro ].freeze
  end
end
