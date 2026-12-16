# A question's page in Revisão (D-09, spec/04 §4; the owner's pick L of `pergunta`, "Painel do Claude Code"): the
# conversation with the agent, its steps folded into one row, and the question pinned above it with its options, read
# only. Question::Page reads every part, so the page asks the same number of queries however long the thread is.
# Answering, replying and dropping arrive with P3-08.
class QuestionsController < ApplicationController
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
  end
end
