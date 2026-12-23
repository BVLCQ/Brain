# Moving a card between the board's columns (E-20): what dragging a card does, and what its ← and → press. The model
# decides what the column means and refuses what it cannot (Task::Movable, Brain 2's dropPlan): the owner's board answers
# a refusal by keeping the card where it was, with the model's reason in a toast. A move records the verbs it means, a
# park and a status change, each in its own class, so the command is a fact at the layer and the model refuses a park to
# anyone but the owner's voice; its undo is the undo of those events.
class Tasks::MovesController < ApplicationController
  include TaskScoped

  command "actions.move", on: :create, kind: :fact, owner_word: :guarded, inverse: "events.undo", scope: :task, ui: true,
    params: { column: { type: :string, enum: Task::Movable::COLUMNS, required: true } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { column: "fazendo" }

  def create
    column = params.dig(:task, :column).to_s
    from = @task.board_column
    @task.move_to(column, **provenance)

    respond_with_task t(from == column ? "tasks.acts.not_moved" : "tasks.acts.moved", code: @task.code,
      column: t(column, scope: "tasks.board.columns"))
  end
end
