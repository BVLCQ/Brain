# Only the owner answers (D-09; Brain 2's `ask answer`, `question.answered` by=owner and NIGHT_FORBIDDEN): in his
# session, or through an agent relaying his words. An agent alone is sent to his gate, and Auto-sync never answers. An
# answer outside the options is free text (`free`), and so is any answer to a question without options. Retracting the
# answer, the owner's too, is its inverse, while the agent has not applied it.
module Question::Answerable
  extend ActiveSupport::Concern

  included do
    acts :answered, as: :owner_act, undo: ->(event, **provenance) { retract_answer(reason: event.undo_reason, **provenance) }
    acts :answer_retracted, as: :owner_act, undo: ->(event, **provenance) {
      before = event.particulars["before"]
      respond(answer: before["answer"], **{ occurred_on: before["answered_on"].to_date }.merge(provenance))
    }
  end

  def respond(answer:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:answered, :answer_owner_only)
    refuse_to(:answered, :answer_required, field: :answer) if answer.blank?
    refuse_to(:answered, :not_open, status:) unless pending?

    transaction do
      free = options.empty? || options.exclude?(answer)
      update!(status: "respondida", answer:, free:, answered_on: occurred_on || Current.today)
      track_event :answered, particulars: { answer:, free: }, prov:, source:, occurred_on:
    end
  end

  def retract_answer(reason:, prov: nil, source: nil, occurred_on: nil)
    require_owner_gate(:answer_retracted, :answer_owner_only)
    refuse_to(:answer_retracted, :reason_required, field: :reason) if reason.blank?
    refuse_to(:answer_retracted, :not_answered, status:) unless status == "respondida"
    refuse_open_twin(:answer_retracted)

    transaction do
      before = { answer:, free:, answered_on: answered_on.iso8601 }
      update!(status: "aberta", answer: nil, free: false, answered_on: nil)
      track_event :answer_retracted, particulars: { reason:, before: }, prov:, source:, occurred_on:
    end
  end
end
