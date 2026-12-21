# The queue as an agent reads it (`review.queue`, spec/03 §5's `brain_review`, spec/07 §4): what waits for the owner,
# item by item as Revisão shows it (optionally one kind), and beside it the questions the owner answered and the agent
# has yet to apply, which step 0 of every `update` and `dump` applies before anything else, recording how. A read: a
# token's read scope reaches it and writes nothing.
class Reviews::QueuesController < ApplicationController
  include JsonOnly

  command "review.queue", on: :show, kind: :read, ui: false, params: { kind: { type: :string, max: 40 } }, example: { kind: "ask" }

  def show
    @queue = ReviewQueue.new(kind: params[:kind].presence)
    @items = @queue.items
    @answered = Question.answered.order(:answered_on, :code).to_a
  end
end
