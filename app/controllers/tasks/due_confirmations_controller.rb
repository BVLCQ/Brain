# Confirmar prazo (c; G-09): the agent's suggested due date, purple until now, turns firm and keeps the reason it was
# suggested for (Task::Dueable). Only the owner confirms, in person or relayed with his words: an owner act. `due` is the
# date he saw: when the agent changed it since, he is told the new one and asked again. The undo of the confirmation brings
# the suggestion back.
class Tasks::DueConfirmationsController < ApplicationController
  include TaskScoped

  command "actions.confirm_due", on: :create, kind: :owner_act, inverse: "events.undo", scope: :task, ui: true,
    params: { due: { type: :string, code: true, required: true, max: 100, input: :none } }.merge(Brain::Commands::Declaration::PROVENANCE),
    example: { due: "2026-12-16" }

  def create
    @task.confirm_due(seen: params.dig(:task, :due), **provenance)
    respond_with_task t("tasks.acts.due_confirmed", code: @task.code, day: helpers.day_label(@task.due_on))
  end

  private
    # A page drawn before the date went with the click sends none: he is asked again, in words for him.
    def refuse_on_page(error)
      error = Brain::Error::Validation.new(t("tasks.due.confirm_again")) if error.is_a?(Brain::Error::Usage) && !request.format.json?
      super
    end
end
