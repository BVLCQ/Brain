module Brain
  module Extensions
    # An extension that breaks a rule of spec/11 (R13, R11, the manifest's shape). The reason names the rule; the
    # message is PT-BR, from extensions.refusals.
    class Refused < Brain::Error::Validation
      attr_reader :reason

      def initialize(reason, field: nil, **values)
        @reason = reason
        super(I18n.t(reason, scope: "extensions.refusals", field:, **values), field:)
      end
    end
  end
end
