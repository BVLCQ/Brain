# \"Responder e retomar\" (D-09, spec/04 §5, spec/07 §4; the owner's pick L of `pergunta\"): the owner answers and the
# agent's session resumes with the answer, under Brain's restriction, when the question's run holds a session (Question
# #resume). An open question is answered first (\"liberar sempre\" on a permission question grants its rule); an answered
# one resumes with the answer it has. Through the `confirm` gate, in person or relayed; never an agent alone, never
# Auto-sync. The run's card follows the session live on the question's page. Its undo takes the job out of the queue and the answer
# back, and is refused once the session began: the agent has the answer by then, and each change it makes has its own undo.
class Questions::ResumptionsController < ApplicationController
  include ReviewWrites

  command "questions.resume", on: :create, kind: :owner_act, gate: :confirm, inverse: "events.undo", ui: true,
    params: { answer: { type: :string, max: Question::TEXT_MAX }, **Brain::Commands::Declaration::PROVENANCE },
    example: { answer: "caio-demo" }

  before_action :set_question

  def create
    run = @question.resume(answer: params[:answer], url: request.base_url, **provenance)

    respond_with_review t("questions.resumptions.create.started", code: @question.code, agent: run.harness.name),
      { code: @question.code, status: @question.status, answer: @question.answer, run: { id: run.id, code: run.code, path: run_path(run) } }
  end

  private
    def set_question
      @question = Question.find_by!(code: Codes.parse(params[:question_id]))
    end

    # The question, the answer it resumes with, given or already there, the rule that grants and the agent it wakes.
    def gate_plan
      @question.resumption(answer: params[:answer])
    end

    # What it says of any answer, and of one that grants the agent a rule.
    def gate_words
      planned.grant ? { when_text: "#{t("gates.whens.questions.resume")} #{t("questions.answers.gate.grants")}" } : super
    end
end
