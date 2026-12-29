# Depois (z): put off on purpose, and back (Task::Parkable; Brain 2's `action update --park | --unpark --by owner`). A
# parked task leaves the focus and "esta semana" and is never late. Parking is the owner's decision alone, in person or
# relayed with his words, so it is an owner act; each is the other's inverse.
class Tasks::ParkingsController < ApplicationController
  include TaskScoped

  command "actions.park", on: :create, kind: :owner_act, phone: [], inverse: "actions.unpark", scope: :task, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}
  command "actions.unpark", on: :destroy, kind: :owner_act, phone: [], inverse: "actions.park", scope: :task, ui: true,
    params: Brain::Commands::Declaration::PROVENANCE, example: {}

  def create
    @task.park(**provenance)
    respond_with_task t("tasks.acts.parked", code: @task.code)
  end

  def destroy
    @task.unpark(**provenance)
    respond_with_task t("tasks.acts.unparked", code: @task.code)
  end
end
