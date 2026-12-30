# What an extension answers for a page of his (Brain::Extensions.asking). One that asks for a change instead of answering is refused, and the
# page is drawn all the same: `extension_part` says so in its place. Any other fault of its code is an error of the page's, as it was.
module ExtensionAnswers
  REFUSALS = [ Brain::Error::ForbiddenPresence, Brain::Error::GateRequired, Brain::Extensions::Refused ].freeze

  private
    # The block's answer, or nil, with the extension's name in @unanswered, when it was refused.
    def answer_of(extension)
      @unanswered = nil
      yield
    rescue *REFUSALS => error
      Rails.error.report(error, handled: true, context: { extension: })
      @unanswered = extension
      nil
    end

    # What a page shows; one of a record's that names nothing is no page.
    def answer_of_page(page, asked = {})
      answer = answer_of(page.extension) { page.model(asked) }
      raise ActiveRecord::RecordNotFound, "no record #{page.id} on #{page.path}" if page.id && answer.nil? && @unanswered.nil?

      answer
    end
end
