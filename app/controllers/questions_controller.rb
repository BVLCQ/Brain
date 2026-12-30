# A question's page in Revisão (D-09, spec/04 §4; the owner's pick L of `pergunta`, \"Painel do Claude Code\"): the
# conversation with the agent, its steps folded into one row, and the question pinned above it with its options, read
# only. Question::Page reads every part, so the page asks the same number of queries however long the thread is.
# Answering, replying and dropping are P3-08's; \"Responder e retomar\" (Questions::ResumptionsController) is P4-10's.
#
# `questions.ask` (the `create` face) is the agent's side of the loop (spec/07 §4, D-09): only an agent, Auto-sync or
# the system asks, with the provenance of what it read, and an agent's `allow:` context never plants a rule.
class QuestionsController < ApplicationController
  phone_pages :show

  command "questions.ask", on: :create, kind: :fact, owner_word: :guarded, agent_only: true, inverse: "questions.drop", ui: false,
    params: {
      text: { type: :string, required: true, max: Question::TEXT_MAX }, options: { type: :strings, max_items: 12, max: 200 },
      context: { type: :strings, max_items: 20, max: 100 }, kind: { type: :string, enum: Question::KINDS },
      run: { type: :string, code: true, max: Question::RUN_MAX, input: :none }, **Brain::Commands::Declaration::PROVENANCE
    },
    example: { text: "Quem é \"o empreiteiro\" da reunião de sexta?", options: [ "caio-demo", "outra pessoa" ], context: [ "SRC-0901" ],
      kind: "identidade", prov: "observado", source: "SRC-0901" }

  def show
    page = Question::Page.new(params[:id], review_queue: @shell&.review_queue)

    @question = page.question
    @title = page.title
    @text = page.text
    @how = page.how
    @drop_reason = page.drop_reason
    @thread = page.thread
    @context = page.context
    @position = page.position
    @source_path = page.source_path
    @next_item = page.next_item
    @events = page.events
    # Resuming runs an agent, which a phone does not: its answer waits for the agent, as any other.
    @resumable = page.resumable? && !Current.from_a_phone?
    @from_reading = @question.from_reading?
    @resume_run = page.resume_run
  end

  # The agent asks (Brain 2's `ask add`): the same open question when the text and context match one (nothing recorded),
  # else a new one; `newly_asked` says which.
  def create
    @question = Question.ask(text: params[:text], options: params[:options] || [], context: params[:context] || [], kind: params[:kind] || "outro",
      run: params[:run], **provenance)

    render :create, layout: "command", status: (@question.newly_asked? ? :created : :ok)
  end

  private
    def provenance
      params.permit(:prov, :source).to_h.symbolize_keys.compact_blank
    end
end
