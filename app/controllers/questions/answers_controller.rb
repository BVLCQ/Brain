# A question's answer (D-09; Brain 2's `ask answer`): only the owner answers, in his session or through an agent relaying
# his words, and Auto-sync never does. An answer among the options, or in his own words (free, "Outra coisa"). It goes
# through the `confirm` gate: an option's control carries its ticket, which binds that answer, so it answers at once; an
# answer the page cannot know (his own words, an option picked from a list), or one that grants the agent a rule, opens the
# dialog, which shows it.
#
# Desfazer a resposta takes it back, with a reason (the `reason` gate), while the agent has not applied it; once
# applied, each change the agent made has its own undo, and the control is gone.
class Questions::AnswersController < ApplicationController
  include ReviewWrites

  command "questions.answer", on: :create, kind: :owner_act, phone: true, gate: :confirm, inverse: "questions.retract_answer", ui: true,
    params: { answer: { type: :string, required: true, max: 2_000 } }, example: { answer: "caio-demo" }
  command "questions.retract_answer", on: :destroy, kind: :owner_act, gate: :reason, inverse: "questions.answer", ui: true,
    params: { reason: { type: :string, max: 2_000 } }, example: { reason: "respondi a pergunta errada" }

  before_action :set_question

  def create
    @question.respond(answer: params[:answer])

    respond_with_review t("questions.answers.create.answered", code: @question.code), state
  end

  def destroy
    @question.retract_answer(reason: params[:reason])

    respond_with_review t("questions.answers.destroy.retracted", code: @question.code), state
  end

  private
    def set_question
      @question = Question.find_by!(code: Codes.parse(params[:question_id]))
    end

    def state
      { code: @question.code, status: @question.status, answer: @question.answer, free: @question.free }
    end

    # The question, the answer given or taken back, and the rule that goes with it: shown, bound and written as one
    # (Question::Answering).
    def gate_plan
      action_name == "create" ? @question.answering(answer: params[:answer]) : @question.retraction
    end

    # A permission acts outside Brain, which the gate's own sentence says nothing does.
    def gate_words
      action_name == "create" && planned.grant ? { when_text: t("questions.answers.gate.grants") } : super
    end
end
