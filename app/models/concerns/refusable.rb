# A domain method's refusal (F-06 `validation`), worded from the model's locale scope (`tasks.refusals`) and named
# for the event it would have recorded (`task_closed: …`).
module Refusable
  extend ActiveSupport::Concern

  class_methods do
    def refusal(verb, key, field: nil, **interpolations)
      Brain::Error::Validation.new(I18n.t(key, scope: refusal_scope, action: "#{model_name.element}_#{verb}", **interpolations),
        field: field&.to_s)
    end

    # Where the refusals are worded: the model's own locale scope, `tasks.refusals` for Task.
    def refusal_scope
      "#{model_name.collection}.refusals"
    end

    # An owner act (ADR-0003 class 3) is refused while nobody is present (D-10), and sends anyone but the owner, in
    # person or relayed with his words, to his gate in Revisão (`gate_required`, with the record's code).
    def require_owner_gate(verb, key, code: nil)
      action = "#{model_name.element}_#{verb}"

      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action:)
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired.new(I18n.t(key, scope: refusal_scope, action:, code:), review_code: code)
      end
    end
  end

  private
    def refuse_to(verb, key, field: nil, **interpolations)
      raise self.class.refusal(verb, key, field:, code: try(:code), **interpolations)
    end

    def require_owner_gate(verb, key)
      self.class.require_owner_gate(verb, key, code: try(:code))
    end
end
