# The answer of "Testar a recuperação" (P5-10a, spec/05 §7): the owner's question to the router, exactly what an
# agent's `memory.recall` answers, shown as the /ask panel shows it — each part with its leg and its source, up to
# five, "Não consta" when nothing grounds one, memory off said in words. It is a read, in the owner's session on both
# faces (the agents have `memory.recall`); it reaches only what the router already reaches, under the purposes it
# already has, and writes nothing — no conversation, no event.
class Configurations::MemoryRecallTestsController < Configurations::BaseController
  include RefusedOnPage

  def show
    question = params[:pergunta].to_s.strip
    raise Brain::Error::Usage.new(t("configurations.memory_recall_tests.show.blank"), field: "pergunta") if question.blank?
    raise Brain::Error::Usage.new(t("configurations.memory_recall_tests.show.too_long", max: Memory::QUESTION_MAX), field: "pergunta") if question.size > Memory::QUESTION_MAX

    @recall = Memory::Router.new.recall(question)
    summary = @recall.none? ? t(".none") : t(".found", count: @recall.parts.size)

    respond_to do |format|
      format.html
      format.json { render json: { ok: true, data: @recall.as_json, summary: } }
    end
  end
end
