# Descartar a question (D-09; Brain 2's `ask drop`), open or answered, with a reason the `reason` gate asks in its dialog.
# Anyone present discards, an agent with its provenance; never Auto-sync, whose run needs the owner present (`attended`:
# the catalog says so, and the model refuses it too). Desfazer reopens it as it was.
class Questions::DropsController < ApplicationController
  include ReviewWrites

  command "questions.drop", on: :create, kind: :fact, owner_word: :guarded, gate: :reason, inverse: "events.undo", ui: true, attended: true,
    params: { reason: { type: :string, max: 2_000 }, **Brain::Commands::Declaration::PROVENANCE },
    example: { reason: "já resolvido na reunião de sexta" }

  before_action :set_question

  def create
    @question.drop(reason: params[:reason], **provenance)

    respond_with_review t("questions.drops.create.dropped", code: @question.code), { code: @question.code, status: @question.status, reason: @question.drop_reason }
  end

  private
    def set_question
      @question = Question.find_by!(code: Codes.parse(params[:question_id]))
    end

    def gate_preview
      [ Gate::Line.say("questions.answers.gate.question", text: @question.text) ]
    end
end
