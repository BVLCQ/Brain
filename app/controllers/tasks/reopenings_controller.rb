# Reabrir (o; E-forms-map row 18; Brain 2's `action reopen`): a closed or dropped task opens again, and says why. The
# `reason` gate asks the reason in its dialog, with no prefill (spec/04 §5), and the reason stays in the event. It is an
# owner act (Task::Reopenable): the owner, or an agent relaying his words. Its undo puts the task back as it was, closed
# or dropped, from what the reopening recorded, so the inverse is the undo of that event.
class Tasks::ReopeningsController < ApplicationController
  include TaskScoped

  command "actions.reopen", on: :create, kind: :owner_act, gate: :reason, inverse: "events.undo", scope: :task, ui: true,
    params: { reason: { type: :string, max: 500 } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { reason: "o fornecedor reabriu o pedido" }

  def create
    @task.reopen(reason: params.dig(:task, :reason).to_s.strip, **provenance)
    respond_with_task t("tasks.acts.reopened", code: @task.code)
  end

  private
    # What he reopens, and the open proposals it settles.
    def gate_plan
      Gate::Plan.new(lines: [ Gate::Line.say("tasks.gates.reopen", code: Gate::Line.id(@task.code), title: @task.title), *@task.settled_by_touching.map(&:line) ])
    end
end
