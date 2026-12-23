# What answering a question writes, or taking its answer back, worked out before anything is written (Question::Answerable):
# the question, the answer, and the rule that goes with it, granted (`given`), revoked (`taken`) or left in force (`kept`).
# `lines` is what the gate shows, `to_h` what the owner's ticket binds, and the act writes these values (ADR-0003, #102).
Question::Answering = Data.define(:text, :answer, :grant, :effect) do
  def lines
    [ Gate::Line.say("questions.answers.gate.question", text:), Gate::Line.say("questions.answers.gate.answer", answer:), *grant&.public_send(effect) ]
  end
end
