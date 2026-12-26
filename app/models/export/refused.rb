# What stops an export, or its undo, by a key its words are under (`exports.refusals`).
class Export::Refused < Brain::Error::Validation
  attr_reader :reason

  def initialize(reason, field: "local", **values)
    @reason = reason.to_sym
    super(I18n.t(@reason, scope: "exports.refusals", **values), field:)
  end
end
