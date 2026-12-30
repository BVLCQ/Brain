# Descartar (x; E-forms-map row 16; Brain 2's `action drop`): the task leaves the board and the counts, at one press and
# with Desfazer. Nobody is asked why (Q-38): a reason an agent gives stays in the event. It is an owner act
# (Task::Droppable): the owner, or an agent relaying his words; an agent alone proposes it in Revisão. Its inverse is
# reopening.
class Tasks::DropsController < ApplicationController
  include TaskScoped

  command "actions.drop", on: :create, kind: :owner_act, phone: %i[ reason ], inverse: "actions.reopen", scope: :task, ui: true,
    params: { reason: { type: :string, max: 500 }, duplicate_of: { type: :string, code: true, max: 100, input: :none } }
      .merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "a reforma já resolve" }

  def create
    @task.drop(reason: params.dig(:task, :reason).to_s.strip, duplicate_of: params.dig(:task, :duplicate_of).presence, **provenance)
    respond_with_task t("tasks.acts.dropped", code: @task.code)
  end
end
