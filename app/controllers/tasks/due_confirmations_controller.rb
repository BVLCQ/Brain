# Confirmar prazo (c; G-09): the agent's suggested due date, purple until now, turns firm and keeps the reason it was
# suggested for (Task::Dueable). Only the owner confirms, in person or relayed with his words: an owner act. The undo of
# the confirmation brings the suggestion back.
class Tasks::DueConfirmationsController < ApplicationController
  include TaskScoped

  command "actions.confirm_due", on: :create, kind: :owner_act, inverse: "events.undo", scope: :task, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  def create
    @task.confirm_due(**provenance)
    respond_with_task t("tasks.acts.due_confirmed", code: @task.code, day: helpers.day_label(@task.due_on))
  end
end
