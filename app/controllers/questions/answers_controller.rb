# A question's answer (D-09; Brain 2's `ask answer`): only the owner answers, in his session or through an agent relaying
# his words, and Auto-sync never does. An answer among the options, or in his own words (free, "Outra coisa"). It goes
# through the `confirm` gate: an option's control carries its ticket, which binds that answer, so it answers at once; an
# answer the page cannot know (his own words, an option picked from a list) opens the dialog, which shows it.
#
# Desfazer a resposta takes it back, with a reason (the `reason` gate), while the agent has not applied it; once
# applied, each change the agent made has its own undo, and the control is gone.
class Questions::AnswersController < ApplicationController
  include ReviewWrites

  command "questions.answer", on: :create, kind: :owner_act, gate: :confirm, inverse: "questions.retract_answer", ui: true,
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

    # What the gate's dialog shows: the question, and the answer that will be given or taken back. Both are text an
    # agent or the owner wrote, escaped where the dialog shows them.
    def gate_preview
      gate_lines(action_name == "create" ? params[:answer] : @question.answer).map { Gate::Dialog.shown(it) }
    end

    # The answer given is a param; the one taken back is the question's, so the ticket binds it as shown.
    def gate_plan
      Gate::Plan.new(lines: gate_lines(@question.answer)) if action_name == "destroy" && @question.answer
    end

    def gate_lines(answer)
      [ t("questions.answers.gate.question", text: AgentText.new(@question.text, tags: {}).line), t("questions.answers.gate.answer", answer:) ]
    end
end
