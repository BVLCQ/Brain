# A domain method's refusal (F-06 `validation`), worded from the model's locale scope (`tasks.refusals`) and named
# for the event it would have recorded (`task_closed: …`).
module Refusable
  extend ActiveSupport::Concern

  class_methods do
    def refusal(verb, key, field: nil, **interpolations)
      Brain::Error::Validation.new(I18n.t(key, scope: "#{model_name.collection}.refusals", action: "#{model_name.element}_#{verb}",
        **interpolations), field: field&.to_s)
    end
  end

  private
    def refuse_to(verb, key, field: nil, **interpolations)
      raise self.class.refusal(verb, key, field:, code: try(:code), **interpolations)
    end
end
