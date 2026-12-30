# The answer of "Testar a recuperação" (P5-10a, spec/05 §7): the owner's question to the router, exactly what an
# agent's `memory.recall` answers, shown as the /ask panel shows it — each part with its leg and its source, up to
# five, "Não consta" when nothing grounds one, and the card's banner (memory off; no provider on; the server not
# answering) said in the summary too. It is a read, in the owner's session on both faces (the agents have
# `memory.recall`); it reaches only what the router already reaches, under the purposes it already has, and writes
# nothing — no conversation, no event. A GET with no question at all is the card's resting state (200, the field, no
# answer); a question present but blank, or over the cap, is refused on both faces: the page comes back with the
# refusal beside the field (422), the JSON with the one error envelope.
class Configurations::MemoryRecallTestsController < Configurations::BaseController
  include AsksMemoryProvider, RefusedOnPage

  def show
    if params.key?(:pergunta)
      question = params[:pergunta].to_s.strip
      raise Brain::Error::Usage.new(t("configurations.memory_recall_tests.show.blank"), field: "pergunta") if question.blank?
      raise Brain::Error::Usage.new(t("configurations.memory_recall_tests.show.too_long", max: Memory::QUESTION_MAX), field: "pergunta") if question.size > Memory::QUESTION_MAX

      @recall = Memory::Router.new.recall(question)
    end

    respond_to do |format|
      format.html
      format.json do
        summary = if @recall
          result = @recall.none? ? (@recall.no_answer == "none" ? t(".none") : t("memory.recall.#{@recall.no_answer}")) : [ t(".found", count: @recall.parts.size), Memory::Recall.missing_sentence(@recall.missing) ].compact.join(" ")
          result
        else
          t("configurations.memory_recall_tests.show.resting")
        end
        state = Memory::Overview.recall_state
        summary = "#{t("configurations.memory.recall_test.#{state}")} #{summary}" unless state == :on

        json_ok @recall&.as_json, summary
      end
    end
  rescue Brain::Error::Usage => error
    respond_to do |format|
      format.html { @refusal = error.message; render :show, status: :unprocessable_content }
      format.json { render json: { ok: false, error: { code: "usage", message: error.message } }, status: :unprocessable_content }
    end
  end

  private
    def json_ok(data, summary)
      render json: { ok: true, data:, summary: }
    end
end
