module Brain
  module Extensions
    # An extension that breaks a rule of spec/11 (R13, R11, the manifest's shape). The reason names the rule; the
    # message is PT-BR, from extensions.refusals.
    #
    # The sentence is worded when it is read, not when the rule breaks: at a start the extensions register before Rails has
    # set the locale and read the texts, and it would be "Translation missing" (#375). A text inside it waits too (`text`).
    class Refused < Brain::Error::Validation
      attr_reader :reason

      def initialize(reason, field: nil, **values)
        @reason = reason
        @values = values
        super(reason.to_s, field:)
      end

      # A value of the sentence that is a text itself, by its key and with values of its own.
      def self.text(key, **values) = ->(_values) { I18n.t(key, **values) }

      def to_s = I18n.t(reason, scope: "extensions.refusals", field: details[:field], **@values)

      # The names that go round, when what was refused is a circle of dependencies (Resolver).
      def cycle = @values[:cycle].to_s.split(" → ")
    end
  end
end
